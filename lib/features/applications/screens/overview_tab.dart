import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/application.dart';
import '../data/deployments.dart';
import '../data/repository.dart';
import '../routes.dart';
import '../widgets/deployment_row.dart';
import '../widgets/links.dart';

const buildPackNames = {
  'railpack': 'Railpack',
  'nixpacks': 'Nixpacks',
  'static': 'Static',
  'dockerfile': 'Dockerfile',
  'dockercompose': 'Docker Compose',
  'dockerimage': 'Docker image',
};

class OverviewTab extends ConsumerWidget {
  const OverviewTab(this.app, {super.key, required this.place, required this.onTab});
  final AppInfo app;
  final AppPlace? place;
  final ValueChanged<String> onTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final restarts = app.json.integer('restart_count') ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (restarts > 0 && app.json.str('last_restart_type') == 'crash') ...[
          Callout(
            'Restarted ${count(restarts, 'time')}, last ${timeAgo(app.json.date('last_restart_at'))}. The logs may say why.',
            title: 'It keeps crashing',
            tone: Tone.warning,
            action: AppButton('Open logs', onPressed: () => onTab('logs')),
          ),
          const SizedBox(height: Gap.m),
        ],
        AppGrid(
          minWidth: 420,
          children: [
            _Details(app, place),
            Column(
              children: [
                _Latest(app, onTab),
                const SizedBox(height: Gap.m),
                _Domains(app),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _Details extends ConsumerWidget {
  const _Details(this.app, this.place);
  final AppInfo app;
  final AppPlace? place;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final j = app.json, p = place;
    final server = ref.watch(appServersProvider(app.uuid)).value?.where((s) => s.primary).firstOrNull;
    final image = [j.str('docker_registry_image_name'), j.str('docker_registry_image_tag')].nonNulls.join(':');
    return AppSection(
      title: 'Details',
      padded: false,
      child: AppRows(
        children: [
          DetailRow('Status', null, child: StatusBadge(ResourceStatus.parse(app.status))),
          if (j.str('description') case final text?) DetailRow('Description', text),
          DetailRow('Build type', buildPackNames[app.buildPack] ?? app.buildPack),
          if (app.isGit) ...[
            DetailRow('Repository', j.str('git_repository'), copyable: true),
            DetailRow('Branch', j.str('git_branch')),
            DetailRow('Commit', j.str('git_commit_sha') == 'HEAD' ? 'Latest' : shortCommit(j.str('git_commit_sha'))),
          ],
          if (image.isNotEmpty) DetailRow('Image', image, copyable: true),
          if (p != null)
            AppRow(
              title: p.project,
              subtitle: Text('Project, in ${p.environment}'),
              onTap: () => context.push(Routes.environment(p.projectUuid, p.environmentUuid)),
            ),
          if (server != null)
            AppRow(
              title: server.server,
              subtitle: Text('Server, network ${server.network}'),
              onTap: () => context.push(Routes.server(server.serverUuid)),
            ),
          if (!ResourceStatus.parse(app.status).running && j.date('last_online_at') != null)
            DetailRow('Last online', dateTime(j.date('last_online_at'))),
          DetailRow('Created', dateTime(j.date('created_at'))),
          DetailRow('UUID', app.uuid, copyable: true),
        ],
      ),
    );
  }
}

class _Latest extends ConsumerWidget {
  const _Latest(this.app, this.onTab);
  final AppInfo app;
  final ValueChanged<String> onTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final at = (uuid: app.uuid, page: 0, size: 1);
    return AppSection(
      title: 'Latest deployment',
      padded: false,
      actions: [AppButton('All', onPressed: () => onTab('deployments'))],
      child: AsyncView(
        value: ref.watch(appDeploymentsProvider(at)),
        onRetry: () => ref.invalidate(appDeploymentsProvider(at)),
        loading: const Padding(padding: EdgeInsets.all(Gap.m), child: Skeleton()),
        isEmpty: (d) => d.rows.isEmpty,
        empty: const EmptyState(icon: LucideIcons.rocket, title: 'Not deployed yet', text: 'Deploy to put it online.'),
        data: (d) => DeploymentRow(app, d.rows.first),
      ),
    );
  }
}

class _Domains extends StatelessWidget {
  const _Domains(this.app);
  final AppInfo app;

  @override
  Widget build(BuildContext context) => AppSection(
    title: 'Domains',
    padded: false,
    actions: [AppButton('Manage', onPressed: () => context.push(applicationSettingsRoute(app.uuid, 'domains')))],
    child: app.allDomains.isEmpty
        ? const EmptyState(icon: LucideIcons.globe, title: 'No domains', text: 'Add one to reach it from a browser.')
        : AppRows(children: [for (final d in app.allDomains) LinkRow(d)]),
  );
}
