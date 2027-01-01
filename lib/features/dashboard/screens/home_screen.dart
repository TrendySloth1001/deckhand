import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/session.dart';
import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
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
    ref.invalidate(allResourcesProvider);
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
    if (items.isNotEmpty) {
      body = AppSection(
        title: 'Needs attention',
        padded: false,
        child: AppRows(
          children: [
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
    } else if (history.isLoading && !history.hasValue) {
      // "All good" would be a guess until the deployments are known.
      body = const SkeletonList(rows: 1);
    } else if (s.isEmpty) {
      return const SizedBox.shrink();
    } else {
      body = AppSection(
        child: CalmNote(
          title: 'All good',
          text: history.hasError && !history.hasValue
              ? 'No trouble with your servers and resources. Recent deployments could not be checked.'
              : '${count(s.length, 'server')} and ${count(r.length, 'resource')}, nothing needs your attention.',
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

/// A quiet line with a green dot.
class CalmNote extends StatelessWidget {
  const CalmNote({super.key, required this.title, required this.text});
  final String title, text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const StatusDot(Tone.success, size: 8),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: context.t.title),
            Text(text, style: context.t.dim),
          ],
        ),
      ),
    ],
  );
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
