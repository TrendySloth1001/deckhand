import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/device/logos.dart';
import '../../../core/device/site_view.dart';
import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../../ask/data/subject.dart';
import '../../ask/widgets/ask_card.dart';
import '../../shared_resource/widgets/app_logo.dart';
import '../data/application.dart';
import '../data/deployments.dart';
import '../data/repository.dart';
import '../routes.dart';
import '../widgets/deployment_row.dart';
import '../widgets/links.dart';
import '../widgets/site_preview.dart';

const buildPackNames = {
  'railpack': 'Railpack',
  'nixpacks': 'Nixpacks',
  'static': 'Static',
  'dockerfile': 'Dockerfile',
  'dockercompose': 'Docker Compose',
  'dockerimage': 'Docker image',
};

class OverviewTab extends ConsumerWidget {
  const OverviewTab(this.app, {super.key, required this.place, required this.shortcuts, required this.onTab});
  final AppInfo app;
  final AppPlace? place;

  /// Shown under the status.
  final Widget shortcuts;
  final ValueChanged<String> onTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final restarts = app.json.integer('restart_count') ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Gap.m,
      children: [
        if (restarts > 0 && app.json.str('last_restart_type') == 'crash')
          Callout(
            'Restarted ${count(restarts, 'time')}, last ${timeAgo(app.json.date('last_restart_at'))}. The logs may say why.',
            title: 'It keeps crashing',
            tone: Tone.warning,
            action: AppButton('Open logs', onPressed: () => onTab('logs')),
          ),
        _Top(app),
        AskCard(AskSubject(SubjectKind.application, app.uuid, app.name)),
        shortcuts,
        AppGrid(
          minWidth: 420,
          children: [
            Column(spacing: Gap.m, children: [_Latest(app, onTab), _Source(app)]),
            Column(spacing: Gap.m, children: [_Place(app, place), _Details(app)]),
          ],
        ),
      ],
    );
  }
}

const _latest = (page: 0, size: 1);

/// The status, and the website itself when there is one to see. Side by side where there is room.
class _Top extends ConsumerWidget {
  const _Top(this.app);
  final AppInfo app;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // An app that is only a path of a website, such as an API, has no page of its own.
    final url = app.allDomains.where(ownsSite).firstOrNull;
    final running = ResourceStatus.parse(app.status).running;
    final shows =
        url != null &&
        running &&
        canShowSites &&
        (ref.watch(siteLookProvider(siteHost(url) ?? '')).value?.isPage ?? false);
    if (!shows) return _Summary(app);
    return LayoutBuilder(
      builder: (context, box) => box.maxWidth >= 700
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Gap.m,
              children: [
                Expanded(child: _Summary(app)),
                SizedBox(width: 340, child: SitePreview(url)),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Gap.m,
              children: [_Summary(app), SitePreview(url)],
            ),
    );
  }
}

class _Summary extends ConsumerWidget {
  const _Summary(this.app);
  final AppInfo app;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ResourceStatus.parse(app.status), raw = app.status ?? '';
    final online = app.json.date('last_online_at');
    final domains = app.allDomains;
    final deployments = ref.watch(appDeploymentsProvider((uuid: app.uuid, page: _latest.page, size: _latest.size)));
    final last = deployments.value?.rows.firstOrNull;
    void manage() => context.push(applicationSettingsRoute(app.uuid, 'domains'));
    return SummaryCard(
      tone: status.tone,
      pulse: status.changing,
      title: status.label,
      text: switch (status) {
        _ when raw.contains('unhealthy') => 'The health check fails',
        _ when raw.contains('healthy') => 'The health check passes',
        ResourceStatus(running: true) => 'No health check result',
        ResourceStatus(changing: true) => 'This can take a minute',
        _ when online != null => 'Last online ${timeAgo(online)}',
        _ => 'Not online',
      },
      links: [
        for (final d in domains.take(3)) SummaryLink(_short(d), () => openLink(context, d)),
        if (domains.length > 3)
          SummaryLink('All ${domains.length} domains', manage, icon: LucideIcons.ellipsis, external: false)
        else if (domains.isEmpty)
          SummaryLink('Add a domain', manage, icon: LucideIcons.plus, external: false),
      ],
      metrics: [
        Metric(
          'Built with',
          techNames[techAt(ref, domains.firstOrNull)] ?? buildPackNames[app.buildPack] ?? app.buildPack,
        ),
        if (app.isGit && app.json.str('git_branch') != null) Metric('Branch', app.json.str('git_branch')!),
        Metric(
          last?.restart ?? false ? 'Last restart' : 'Last deploy',
          last != null
              ? timeAgo(last.createdAt)
              : deployments.hasValue
              ? 'Never'
              : '–',
        ),
      ],
    );
  }
}

/// Without https and a lone slash at the end.
String _short(String url) => url.replaceFirst(RegExp('^https?://'), '').replaceFirst(RegExp(r'^([^/]+)/$'), r'$1');

class _Latest extends ConsumerWidget {
  const _Latest(this.app, this.onTab);
  final AppInfo app;
  final ValueChanged<String> onTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final at = (uuid: app.uuid, page: _latest.page, size: _latest.size);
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

class _Source extends StatelessWidget {
  const _Source(this.app);
  final AppInfo app;

  @override
  Widget build(BuildContext context) {
    final j = app.json, repository = j.str('git_repository');
    final image = [j.str('docker_registry_image_name'), j.str('docker_registry_image_tag')].nonNulls.join(':');
    return AppSection(
      title: 'Source',
      padded: false,
      child: AppRows(
        children: [
          if (app.isGit) ...[
            if (repository != null) FactRow(LucideIcons.folderGit2, 'Repository', repository, copyable: true),
            FactRow(
              LucideIcons.gitCommitHorizontal,
              'Commit',
              j.str('git_commit_sha') == 'HEAD' ? 'Latest' : shortCommit(j.str('git_commit_sha')),
            ),
          ],
          if (image.isNotEmpty) FactRow(LucideIcons.container, 'Image', image, copyable: true),
          FactRow(LucideIcons.hammer, 'Build type', buildPackNames[app.buildPack] ?? app.buildPack),
        ],
      ),
    );
  }
}

class _Place extends ConsumerWidget {
  const _Place(this.app, this.place);
  final AppInfo app;
  final AppPlace? place;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = place;
    final server = ref.watch(appServersProvider(app.uuid)).value?.where((s) => s.primary).firstOrNull;
    if (p == null && server == null) return const SizedBox.shrink();
    return AppSection(
      title: 'Where it runs',
      padded: false,
      child: AppRows(
        children: [
          if (p != null)
            FactRow(
              LucideIcons.folder,
              'Project',
              p.project,
              onTap: () => context.push(Routes.environment(p.projectUuid, p.environmentUuid)),
            ),
          if (p != null) FactRow(LucideIcons.layers, 'Environment', p.environment),
          if (server != null) ...[
            FactRow(
              LucideIcons.server,
              'Server',
              server.server,
              onTap: () => context.push(Routes.server(server.serverUuid)),
            ),
            FactRow(LucideIcons.network, 'Network', server.network),
          ],
        ],
      ),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details(this.app);
  final AppInfo app;

  @override
  Widget build(BuildContext context) {
    final domains = app.allDomains.length;
    return AppSection(
      title: 'Details',
      padded: false,
      child: AppRows(
        children: [
          if (app.json.str('description') case final text?) FactRow(LucideIcons.textAlignStart, 'Description', text),
          FactRow(
            LucideIcons.globe,
            'Domains',
            domains == 0 ? 'None' : '$domains',
            onTap: () => context.push(applicationSettingsRoute(app.uuid, 'domains')),
          ),
          FactRow(LucideIcons.calendar, 'Created', dateTime(app.json.date('created_at'))),
          FactRow(LucideIcons.fingerprint, 'UUID', app.uuid, copyable: true),
        ],
      ),
    );
  }
}
