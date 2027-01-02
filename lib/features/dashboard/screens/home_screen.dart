import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../ask/widgets/ask_card.dart';
import '../../../core/auth/session.dart';
import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../core/storage/home_layout.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/attention.dart';
import '../data/deployment_history.dart';
import '../data/deployments.dart';
import '../data/overview.dart';
import '../data/vulnerabilities.dart';
import '../widgets/deployment_row.dart';
import '../widgets/server_rows.dart';

/// Home is an overview, so each list shows only this many.
const _limit = 5;

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(allProjectsProvider);
    ref.invalidate(securityOverviewProvider);
    ref.invalidate(runningDeploymentsProvider);
    ref.invalidate(deploymentHistoryProvider);
    ref.invalidate(homeServersProvider);
    ref.invalidate(resourcesJsonProvider);
    ref.invalidate(resourcesOnceProvider);
    try {
      await Future.wait([ref.read(homeServersProvider.future), ref.read(allResourcesProvider.future)]);
    } catch (_) {
      // The sections show their own errors.
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(sessionProvider.select((s) => s.value?.active?.name)) ?? 'Home';
    final running = ref.watch(runningDeploymentsProvider).value ?? const <Deployment>[];
    return AppPage(
      title: name,
      titleWidget: _ConnectionTitle(name),
      actions: [
        AppIconButton(LucideIcons.search, label: 'Search', onPressed: () => context.push(Routes.search)),
        AppIconButton(LucideIcons.terminal, label: 'Terminal', onPressed: () => context.push(Routes.terminal)),
      ],
      onRefresh: () => _refresh(ref),
      children: [
        _Overview(onRetry: () => _refresh(ref)),
        const AskBar(),
        if (running.isNotEmpty)
          AppSection(
            title: 'Deploying now',
            padded: false,
            child: AppRows(
              children: [for (final d in running) DeploymentRow(d, key: ValueKey(d.uuid), cancellable: true)],
            ),
          ),
        ..._parts(ref.watch(homeLayoutProvider).shown),
      ],
    );
  }
}

/// Servers and projects share a line on a wide screen when they follow each other.
List<Widget> _parts(List<HomePart> shown) {
  Widget of(HomePart p) => switch (p) {
    HomePart.apps => const _Apps(),
    HomePart.servers => const _Servers(),
    HomePart.projects => const _Projects(),
    HomePart.recent => const _Recent(),
  };
  const pair = {HomePart.servers, HomePart.projects};
  return [
    for (var i = 0; i < shown.length; i++)
      if (i + 1 < shown.length && pair.contains(shown[i]) && pair.contains(shown[i + 1]))
        AppGrid(minWidth: 440, children: [of(shown[i]), of(shown[++i])])
      else
        of(shown[i]),
  ];
}

class _ConnectionTitle extends StatelessWidget {
  const _ConnectionTitle(this.name);
  final String name;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    hint: 'Opens your connections',
    child: InkWell(
      borderRadius: context.look.round(Gap.radiusControl),
      onTap: () => context.push(Routes.settings('connections')),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.t.page),
          ),
          const SizedBox(width: 6),
          Icon(LucideIcons.chevronsUpDown, size: 15, color: context.c.fgFaint),
        ],
      ),
    ),
  );
}

class _Overview extends ConsumerWidget {
  const _Overview({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final servers = ref.watch(homeServersProvider), resources = ref.watch(allResourcesProvider);
    final history = ref.watch(deploymentHistoryProvider);
    final both = switch ((servers, resources)) {
      (AsyncValue(hasValue: true, value: final s?), AsyncValue(hasValue: true, value: final r?)) => (s, r),
      _ => null,
    };
    if (both == null) {
      final error = (servers.hasValue ? null : servers.error) ?? (resources.hasValue ? null : resources.error);
      return error == null ? const SkeletonList(rows: 2) : ErrorState(error, onRetry: onRetry);
    }
    final (s, r) = both;
    final items = findAttention(servers: s, resources: r, recent: history.value?.everything.toList() ?? const []);
    if (s.isEmpty && r.isEmpty) return const SizedBox.shrink();
    final Widget body;
    if (items.isEmpty && history.isLoading && !history.hasValue) {
      // "Nothing needs your attention" would be a guess until the deployments are known.
      body = const SkeletonList(rows: 2);
    } else {
      int up(Iterable<ResourceSummary> of) => of.where((x) => x.status.running).length;
      final apps = r.where((x) => x.kind != ResourceKind.database).toList();
      final databases = r.where((x) => x.kind == ResourceKind.database).toList();
      final well = r.where((x) => x.status.running && x.status.tone == Tone.success).length;
      final shaky = r.where((x) => x.status.tone == Tone.warning).length;
      final broken = r.where((x) => x.crashed && !x.status.running && x.status.tone != Tone.warning).length;
      final worst = items.any((i) => i.tone == Tone.error) ? Tone.error : Tone.warning;
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          SummaryCard(
            tone: items.isEmpty ? Tone.success : worst,
            title: apps.isEmpty
                ? 'No apps yet'
                : up(apps) == apps.length
                ? (apps.length == 1 ? 'Your app is running' : 'All ${apps.length} apps are running')
                : '${up(apps)} of ${apps.length} apps are running',
            text: items.isNotEmpty
                ? '${count(items.length, 'thing')} ${items.length == 1 ? 'needs' : 'need'} attention'
                : history.hasError && !history.hasValue
                ? 'Recent deployments could not be checked'
                : 'Nothing needs your attention',
            shares: [
              (Tone.success, well),
              (Tone.warning, shaky),
              (Tone.error, broken),
              (Tone.neutral, r.length - well - shaky - broken),
            ],
            metrics: [
              Metric('Apps', up(apps), of: apps.length, onTap: () => context.go(Routes.apps)),
              Metric('Databases', up(databases), of: databases.length, onTap: () => context.go(Routes.databases)),
              Metric('Servers', s.where((x) => x.ok).length, of: s.length, onTap: () => context.go(Routes.servers)),
            ],
          ),
          if (items.isNotEmpty) _Attention(items),
          const _SecurityNote(),
        ],
      );
    }
    final stale = servers.error ?? resources.error;
    if (stale == null) return body;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Callout(
          '${errorText(stale)} Showing what was loaded before.',
          tone: Tone.warning,
          action: AppButton('Try again', onPressed: onRetry),
        ),
        body,
      ],
    );
  }
}

class _Attention extends StatefulWidget {
  const _Attention(this.items);
  final List<AttentionItem> items;

  @override
  State<_Attention> createState() => _AttentionState();
}

class _AttentionState extends State<_Attention> {
  static const _few = 4;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final items = widget.items, more = items.length - _few;
    return AppSection(
      title: 'Needs attention',
      padded: false,
      actions: [
        // One more row takes no more room than a button for it.
        if (more > 1)
          AppButton(
            _all ? 'Show less' : 'Show $more more',
            onPressed: () {
              setState(() => _all = !_all);
              return null;
            },
          ),
      ],
      child: AppRows(
        children: [
          for (final i in _all || more <= 1 ? items : items.take(_few))
            AppRow(
              title: i.title,
              leading: i.resource == null ? const RowIcon(LucideIcons.server) : LogoById(i.resource, i.title),
              subtitle: Row(
                children: [
                  StatusDot(i.tone),
                  const SizedBox(width: 6),
                  Expanded(child: Text(i.text)),
                ],
              ),
              onTap: () => context.push(i.route),
            ),
        ],
      ),
    );
  }
}

/// The favourites, or the first apps for someone who has none.
class _Apps extends ConsumerWidget {
  const _Apps();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chosen = ref.watch(favouritesProvider);
    final all = ref.watch(resourceItemsProvider).value;
    if (all == null || all.isEmpty) return const SizedBox.shrink();
    final byId = {for (final r in all) r.uuid: r};
    // One that was deleted in Coolify is just left out.
    final favourites = [for (final f in chosen) ?byId[f]];
    final apps = [
      for (final r in all)
        if (r.kind != ResourceKind.database) r,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final shown = favourites.isEmpty ? apps.take(8).toList() : favourites;
    if (shown.isEmpty) return const SizedBox.shrink();
    return AppSection(
      title: favourites.isEmpty ? 'Apps' : 'Favourites',
      actions: [
        AppButton(
          'See all',
          onPressed: () {
            context.go(Routes.apps);
            return null;
          },
        ),
      ],
      padded: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: AppIcons(shown, onChanged: () => ref.invalidate(resourcesJsonProvider)),
      ),
    );
  }
}

class _SecurityNote extends ConsumerWidget {
  const _SecurityNote();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(securityOverviewProvider).value ?? const [];
    final n = list.where((r) => r.security.status == 'update_now').length;
    if (n == 0) return const SizedBox.shrink();
    return Callout(
      n == 1 ? '1 resource needs a security update now.' : '$n resources need a security update now.',
      tone: Tone.warning,
      action: AppButton(
        'Review',
        onPressed: () {
          context.push(Routes.vulnerabilities);
          return null;
        },
      ),
    );
  }
}

class _Servers extends ConsumerWidget {
  const _Servers();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(homeServersProvider);
    // The top of the page already shows the error.
    if (value.hasError && !value.hasValue) return const SizedBox.shrink();
    final all = value.value ?? const <ServerSummary>[];
    return _ListSection(
      title: 'Servers',
      loading: !value.hasValue,
      total: all.length,
      route: Routes.servers,
      empty: const EmptyState(icon: LucideIcons.server, title: 'No servers yet', text: 'Add one in Servers.'),
      rows: [for (final s in all.take(_limit)) ServerRow(s, key: ValueKey(s.uuid))],
    );
  }
}

class _Projects extends ConsumerWidget {
  const _Projects();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(allProjectsProvider);
    if (value.hasError && !value.hasValue) {
      return AppSection(
        title: 'Projects',
        child: ErrorState(value.error!, onRetry: () => ref.invalidate(allProjectsProvider)),
      );
    }
    final all = value.value ?? const <ProjectSummary>[];
    // Only the overview of security updates says which project a resource is in.
    final known = ref.watch(securityOverviewProvider).value;
    final byId = {for (final r in ref.watch(resourceItemsProvider).value ?? const <ResourceItem>[]) r.uuid: r};
    List<ResourceItem> of(ProjectSummary p) => [
      for (final r in known ?? const [])
        if (r.projectUuid == p.uuid) ?byId[r.uuid],
    ];
    String? contents(ProjectSummary p) =>
        known == null ? p.description : count(known.where((r) => r.projectUuid == p.uuid).length, 'resource');
    return _ListSection(
      title: 'Projects',
      loading: !value.hasValue,
      total: all.length,
      route: Routes.projects,
      empty: const EmptyState(
        icon: LucideIcons.layers,
        title: 'No projects yet',
        text: 'Create your first one in Projects.',
      ),
      rows: [
        for (final p in all.take(_limit))
          AppRow(
            title: p.name,
            leading: AppLogo(p.name, sites: [for (final r in of(p)) r.domain]),
            subtitle: contents(p) == null ? null : Text(contents(p)!, maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: () => context.push(Routes.project(p.uuid)),
          ),
      ],
    );
  }
}

class _ListSection extends StatelessWidget {
  const _ListSection({
    required this.title,
    required this.loading,
    required this.total,
    required this.route,
    required this.empty,
    required this.rows,
  });
  final String title, route;
  final bool loading;
  final int total;
  final Widget empty;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    if (loading) return const SkeletonList(rows: 3);
    return AppSection(
      title: title,
      padded: false,
      actions: [
        if (total > rows.length || rows.isEmpty)
          AppButton(rows.isEmpty ? 'Open' : 'See all $total', onPressed: () => context.go(route)),
      ],
      child: rows.isEmpty ? empty : AppRows(children: rows),
    );
  }
}

class _Recent extends ConsumerWidget {
  const _Recent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(deploymentHistoryProvider);
    return AppSection(
      title: 'Recent deployments',
      padded: false,
      actions: [AppButton('See all', onPressed: () => context.go(Routes.activity))],
      child: AsyncView(
        value: history,
        onRetry: () => ref.invalidate(deploymentHistoryProvider),
        loading: const SkeletonList(rows: 3),
        isEmpty: (h) => h.finished().isEmpty,
        empty: const EmptyState(
          icon: LucideIcons.rocket,
          title: 'No deployments yet',
          text: 'They show here once you deploy an application.',
        ),
        data: (h) =>
            AppRows(children: [for (final d in h.finished().take(_limit)) DeploymentRow(d, key: ValueKey(d.uuid))]),
      ),
    );
  }
}
