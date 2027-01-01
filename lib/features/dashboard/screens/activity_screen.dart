import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/deployment_history.dart';
import '../data/deployments.dart';
import '../data/overview.dart';
import '../widgets/deploy_actions.dart';
import '../widgets/deployment_row.dart';
import '../widgets/pager.dart';

const _statuses = [
  Option('all', 'All statuses'),
  Option('active', 'Queued and running'),
  Option('finished', 'Finished'),
  Option('failed', 'Failed'),
  Option('cancelled-by-user', 'Cancelled'),
];

class ActivityScreen extends ConsumerStatefulWidget {
  const ActivityScreen({super.key});
  @override
  ConsumerState<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends ConsumerState<ActivityScreen> {
  String _status = 'all';
  String _app = 'all';

  /// Why the history of the chosen application is missing.
  Object? _appError;
  bool _appLoading = false;

  Future<void> _refresh() async {
    setState(() => _appError = null);
    ref.invalidate(runningDeploymentsProvider);
    ref.invalidate(deploymentHistoryProvider);
    try {
      await ref.read(deploymentHistoryProvider.future);
    } catch (_) {
      // Shown in the list.
    }
  }

  Future<void> _pickApp(String app) async {
    setState(() {
      _app = app;
      _appError = null;
    });
    await _ensureApp();
  }

  /// The history starts with the applications that changed last. Reads the chosen one if it isn't there,
  /// also after the history itself was loaded again.
  Future<void> _ensureApp() async {
    final app = _app, history = ref.read(deploymentHistoryProvider);
    if (app == 'all' || _appLoading || _appError != null) return;
    if (history.isLoading || (history.value?.loaded.containsKey(app) ?? true)) return;
    _appLoading = true;
    Object? problem;
    try {
      await ref.read(deploymentHistoryProvider.notifier).ensureApp(app);
    } catch (e) {
      problem = e;
    }
    _appLoading = false;
    if (!mounted) return;
    if (_app == app && problem != null) return setState(() => _appError = problem);
    // Another application was chosen, or the history was replaced, while this was loading.
    await _ensureApp();
  }

  @override
  Widget build(BuildContext context) {
    final running = ref.watch(runningDeploymentsProvider);
    final history = ref.watch(deploymentHistoryProvider);
    ref.listen(deploymentHistoryProvider, (_, _) => _ensureApp());
    return AppPage(
      title: 'Activity',
      onRefresh: _refresh,
      actions: [AppIconButton(LucideIcons.rocket, label: 'Deploy', onPressed: () => startDeploy(context, ref))],
      children: [
        FilterBar(
          children: [
            AppSelect(
              label: 'Status',
              options: _statuses,
              value: _status,
              onChanged: (v) => setState(() => _status = v),
            ),
            AppSelect<String>(
              label: 'Application',
              options: [
                const Option('all', 'All applications'),
                for (final a in history.value?.apps ?? const <ResourceSummary>[]) Option(a.uuid, a.name),
              ],
              value: _app,
              onChanged: _pickApp,
            ),
          ],
        ),
        if (_status == 'all' || _status == 'active') ?_running(running),
        if (_status != 'active')
          AsyncView(value: history, onRetry: () => ref.invalidate(deploymentHistoryProvider), data: _history),
      ],
    );
  }

  Widget? _running(AsyncValue<List<Deployment>> value) {
    final list = [
      for (final d in value.value ?? const <Deployment>[])
        if (_app == 'all' || d.appUuid == _app) d,
    ];
    if (value.hasValue && list.isEmpty && _status == 'all') return null;
    return AppSection(
      title: 'Running now',
      padded: false,
      child: AsyncView(
        value: value,
        loading: const SkeletonList(rows: 1),
        onRetry: () => ref.invalidate(runningDeploymentsProvider),
        isEmpty: (_) => list.isEmpty,
        empty: const EmptyState(icon: LucideIcons.rocket, title: 'Nothing is being deployed'),
        data: (_) =>
            AppRows(children: [for (final d in list) DeploymentRow(d, key: ValueKey(d.uuid), cancellable: true)]),
      ),
    );
  }

  Widget _history(HistoryState h) {
    final app = _app == 'all' ? null : _app;
    if (app != null && !h.loaded.containsKey(app)) {
      if (_appError == null) return const SkeletonList();
      return ErrorState(_appError!, onRetry: () => _pickApp(app));
    }
    final list = [
      for (final d in h.finished(app: app))
        if (_status == 'all' || d.status == _status) d,
    ];
    final filtered = _status != 'all' || app != null;
    final notifier = ref.read(deploymentHistoryProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        AppSection(
          title: 'Recent',
          padded: false,
          child: list.isEmpty
              ? EmptyState(
                  icon: LucideIcons.rocket,
                  title: filtered ? 'Nothing matches' : 'No deployments yet',
                  text: h.hasOlder(app: app)
                      ? 'Only the newest deployments were searched. Load older ones to look further back.'
                      : filtered
                      ? 'Try another filter.'
                      : 'They show here once you deploy an application.',
                )
              : AppRows(children: [for (final d in list) DeploymentRow(d, key: ValueKey(d.uuid))]),
        ),
        if (h.hasOlder(app: app))
          AppButton(
            'Load older',
            expand: true,
            onPressed: () => runAction(context, () => notifier.loadOlder(app: app)),
          ),
        if (app == null && h.unchecked > 0)
          Callout(
            'Showing the ${count(h.loaded.length, 'application')} that changed last. ${h.unchecked} more were not checked.',
            action: AppButton('Check more', onPressed: () => runAction(context, notifier.checkMoreApps)),
          ),
      ],
    );
  }
}
