import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared_resource/shared_resource.dart';
import 'attention.dart';
import 'deployments.dart';
import 'overview.dart';

@immutable
class AppHistory {
  const AppHistory(this.items, this.total);

  /// Newest first.
  final List<Deployment> items;
  final int total;
  bool get hasMore => items.length < total;
}

@immutable
class HistoryState {
  const HistoryState({required this.apps, required this.loaded});

  /// Every application, the ones that changed last first.
  final List<ResourceSummary> apps;
  final Map<String, AppHistory> loaded;

  int get unchecked => apps.where((a) => !loaded.containsKey(a.uuid)).length;

  /// Older deployments exist before this moment that haven't been loaded, so the merged list stops here.
  DateTime? get _gapFrom {
    DateTime? gap;
    for (final h in loaded.values) {
      final last = h.hasMore && h.items.isNotEmpty ? h.items.last.createdAt : null;
      if (last != null && (gap == null || last.isAfter(gap))) gap = last;
    }
    return gap;
  }

  /// Finished deployments, newest first, without holes: of one application, or of all.
  List<Deployment> finished({String? app}) {
    if (app != null) {
      return [
        for (final d in loaded[app]?.items ?? const <Deployment>[])
          if (!d.active) d,
      ];
    }
    final gap = _gapFrom;
    return [
      for (final h in loaded.values)
        for (final d in h.items)
          if (!d.active && (gap == null || !(d.createdAt ?? gap).isBefore(gap))) d,
    ]..sort(byNewest);
  }

  /// The newest few of each application, holes included. Enough to know how each one ended.
  Iterable<Deployment> get everything => loaded.values.expand((h) => h.items);

  bool hasOlder({String? app}) => app != null ? loaded[app]?.hasMore ?? false : loaded.values.any((h) => h.hasMore);
}

/// Coolify has no list of all past deployments, only one list per application. To keep requests few:
/// the newest page is read for a limited number of applications, a few at a time; nothing is polled;
/// and an application is read again only when one of its running deployments ends.
class DeploymentHistory extends AsyncNotifier<HistoryState> {
  static const appsAtOnce = 20, pageSize = 5, _parallel = 4;

  @override
  Future<HistoryState> build() async {
    _keepForAMinute();
    final api = ref.watch(deploymentsApiProvider);
    // Read, not watched: the list of resources refreshes often and would restart all of this.
    final resources = await ref.read(allResourcesProvider.future);
    final apps = [
      for (final r in resources)
        if (r.kind == ResourceKind.application) r,
    ]..sort((a, b) => (b.updatedAt ?? DateTime(0)).compareTo(a.updatedAt ?? DateTime(0)));
    final loaded = await _firstPages(api, apps.take(appsAtOnce));
    if (ref.mounted) ref.listen(runningDeploymentsProvider, (before, now) => _onRunning(before?.value, now.value));
    return HistoryState(apps: apps, loaded: loaded);
  }

  /// Going back and forth between Home and Activity shouldn't ask for everything again,
  /// but coming back later should.
  void _keepForAMinute() {
    ref.keepAlive();
    DateTime? leftAt;
    ref.onCancel(() => leftAt = DateTime.now());
    ref.onResume(() {
      final left = leftAt;
      if (left == null || DateTime.now().difference(left) < const Duration(minutes: 1)) return;
      // Not allowed while the widget that came back is still being built.
      Future.microtask(() {
        if (ref.mounted) ref.invalidateSelf();
      });
    });
  }

  Future<Map<String, AppHistory>> _firstPages(DeploymentsApi api, Iterable<ResourceSummary> apps) async {
    final out = <String, AppHistory>{};
    Object? problem;
    final queue = apps.iterator;
    Future<void> worker() async {
      while (queue.moveNext()) {
        final uuid = queue.current.uuid;
        try {
          final page = await api.ofApp(uuid, take: pageSize);
          out[uuid] = AppHistory(page.items, page.total);
        } catch (e) {
          // One that was just deleted shouldn't hide the others.
          problem ??= e;
        }
      }
    }

    await Future.wait([for (var i = 0; i < _parallel; i++) worker()]);
    if (out.isEmpty && problem != null) throw problem!;
    return out;
  }

  void _onRunning(List<Deployment>? before, List<Deployment>? now) {
    final s = state.value;
    if (now == null || s == null) return;
    final running = {for (final d in now) d.uuid};
    final ended = {
      for (final d in [...?before, ...s.everything.where((d) => d.active)])
        if (!running.contains(d.uuid)) ?d.appUuid,
    };
    for (final app in ended) {
      refreshApp(app);
    }
  }

  /// Reads the newest page of one application again. Keeps what is there if that fails.
  Future<void> refreshApp(String app) async {
    try {
      final page = await ref.read(deploymentsApiProvider).ofApp(app, take: pageSize);
      _merge(app, page.items, page.total);
    } catch (_) {
      // The next change or a pull to refresh tries again.
    }
  }

  /// Loads the next page of one application, or of whichever ones hold back the merged list.
  Future<void> loadOlder({String? app}) async {
    final s = state.requireValue;
    final gap = s._gapFrom;
    final wanted = app != null
        ? [app]
        : [
            for (final e in s.loaded.entries)
              if (e.value.hasMore && (e.value.items.isEmpty || e.value.items.last.createdAt == gap)) e.key,
          ];
    final api = ref.read(deploymentsApiProvider);
    for (final uuid in wanted) {
      final page = await api.ofApp(uuid, skip: s.loaded[uuid]?.items.length ?? 0, take: app == null ? pageSize : 15);
      _merge(uuid, page.items, page.items.isEmpty ? 0 : page.total);
    }
  }

  /// Reads the next group of applications that haven't been looked at.
  Future<void> checkMoreApps() async {
    final s = state.requireValue;
    final more = await _firstPages(
      ref.read(deploymentsApiProvider),
      s.apps.where((a) => !s.loaded.containsKey(a.uuid)).take(appsAtOnce),
    );
    final now = state.value;
    if (ref.mounted && now != null) state = AsyncData(HistoryState(apps: now.apps, loaded: {...now.loaded, ...more}));
  }

  /// Makes sure one application has been read, for when the list is filtered to it.
  Future<void> ensureApp(String app) async {
    if (state.requireValue.loaded.containsKey(app)) return;
    await loadOlder(app: app);
  }

  void _merge(String app, List<Deployment> page, int total) {
    final s = state.value;
    if (!ref.mounted || s == null) return;
    final byUuid = {
      for (final d in s.loaded[app]?.items ?? const <Deployment>[]) d.uuid: d,
      for (final d in page) d.uuid: d,
    };
    final items = byUuid.values.toList()..sort(byNewest);
    state = AsyncData(HistoryState(apps: s.apps, loaded: {...s.loaded, app: AppHistory(items, total)}));
  }
}

final deploymentHistoryProvider = AsyncNotifierProvider.autoDispose<DeploymentHistory, HistoryState>(
  DeploymentHistory.new,
);
