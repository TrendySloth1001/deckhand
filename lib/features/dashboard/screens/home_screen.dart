import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/session.dart';
import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/attention.dart';
import '../data/deployment_history.dart';
import '../data/deployments.dart';
import '../data/overview.dart';
import '../data/vulnerabilities.dart';
import '../widgets/deployment_row.dart';
import '../widgets/server_rows.dart';

/// The website's dashboard shows this many of each, too.
const _limit = 8;

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(allProjectsProvider);
    ref.invalidate(securityOverviewProvider);
    ref.invalidate(runningDeploymentsProvider);
    ref.invalidate(deploymentHistoryProvider);
    ref.invalidate(homeServersProvider);
    ref.invalidate(resourcesJsonProvider);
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
        _Attention(onRetry: () => _refresh(ref)),
        const _Favourites(),
        const _SecurityNote(),
        if (running.isNotEmpty)
          AppSection(
            title: 'Deploying now',
            padded: false,
            child: AppRows(
              children: [for (final d in running) DeploymentRow(d, key: ValueKey(d.uuid), cancellable: true)],
            ),
          ),
        const AppGrid(minWidth: 440, children: [_Servers(), _Projects()]),
        const _Recent(),
      ],
    );
  }
}

class _ConnectionTitle extends StatelessWidget {
  const _ConnectionTitle(this.name);
  final String name;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    hint: 'Opens your connections',
    child: InkWell(
      borderRadius: BorderRadius.circular(Gap.radiusControl),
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

class _Attention extends ConsumerWidget {
  const _Attention({required this.onRetry});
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
    final Widget body;
    if (items.isEmpty && history.isLoading && !history.hasValue) {
      // "All good" would be a guess until the deployments are known.
      body = const SkeletonList(rows: 1);
    } else if (s.isEmpty) {
      return const SizedBox.shrink();
    } else {
      final apps = r.where((x) => x.kind != ResourceKind.database), up = apps.where((x) => x.status.running).length;
      final worst = items.any((i) => i.tone == Tone.error) ? Tone.error : Tone.warning;
      body = AppSection(
        padded: false,
        child: AppRows(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: StatusLine(
                tone: items.isEmpty ? Tone.success : worst,
                title: apps.isEmpty
                    ? 'No apps yet'
                    : up == apps.length
                    ? (up == 1 ? 'Your app is running' : 'All $up apps are running')
                    : '$up of ${apps.length} apps are running',
                text: items.isNotEmpty
                    ? '${count(items.length, 'thing')} ${items.length == 1 ? 'needs' : 'need'} attention.'
                    : history.hasError && !history.hasValue
                    ? 'Recent deployments could not be checked.'
                    : 'Nothing needs your attention.',
              ),
            ),
            for (final i in items)
              AppRow(
                title: i.title,
                leading: StatusDot(i.tone),
                subtitle: Text(i.text),
                onTap: () => context.push(i.route),
              ),
          ],
        ),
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

/// How everything is, in one line.
class StatusLine extends StatelessWidget {
  const StatusLine({super.key, required this.tone, required this.title, required this.text});
  final Tone tone;
  final String title, text;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    child: Row(
      children: [
        StatusDot(tone, size: 10),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: context.t.page.copyWith(fontSize: 17)),
              Text(text, style: context.t.dim),
            ],
          ),
        ),
      ],
    ),
  );
}

class _Favourites extends ConsumerWidget {
  const _Favourites();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chosen = ref.watch(favouritesProvider);
    final all = ref.watch(resourceItemsProvider).value;
    if (chosen.isEmpty || all == null) return const SizedBox.shrink();
    final byId = {for (final r in all) r.uuid: r};
    // One that was deleted in Coolify is just left out.
    final shown = [for (final f in chosen) ?byId[f]];
    if (shown.isEmpty) return const SizedBox.shrink();
    return AppSection(
      title: 'Favourites',
      subtitle: 'Hold one to deploy, restart or open its logs.',
      padded: false,
      child: AppRows(
        children: [
          for (final r in shown)
            ResourceTile(r, key: ValueKey(r.uuid), onChanged: () => ref.invalidate(resourcesJsonProvider)),
        ],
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
    final resources = ref.watch(securityOverviewProvider).value;
    String? contents(ProjectSummary p) =>
        resources == null ? p.description : count(resources.where((r) => r.projectUuid == p.uuid).length, 'resource');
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
            leading: const RowIcon(LucideIcons.layers),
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
        data: (h) => AppRows(children: [for (final d in h.finished().take(6)) DeploymentRow(d, key: ValueKey(d.uuid))]),
      ),
    );
  }
}
