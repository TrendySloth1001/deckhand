import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/application.dart';
import '../data/deployments.dart';
import '../data/dns.dart';
import '../data/previews.dart';
import '../data/repository.dart';
import '../data/security.dart';
import '../widgets/app_actions.dart';
import 'deployments_tab.dart';
import 'dns_tab.dart';
import 'overview_tab.dart';
import 'previews_tab.dart';
import 'security_tab.dart';
import 'servers_tab.dart';
import 'settings/settings_index.dart';

/// An application's details. With a [tab], one of its sections on a page of its own.
class ApplicationScreen extends ConsumerStatefulWidget {
  const ApplicationScreen(this.uuid, {super.key, this.tab});
  final String uuid;
  final String? tab;

  @override
  ConsumerState<ApplicationScreen> createState() => _ApplicationScreenState();
}

class _ApplicationScreenState extends ConsumerState<ApplicationScreen> {
  void _open(String section) => context.push(Routes.application(widget.uuid, tab: section));

  Future<void> _refresh() async {
    ref.invalidate(appDeploymentsProvider);
    ref.invalidate(rollbackImagesProvider(widget.uuid));
    ref.invalidate(previewsProvider(widget.uuid));
    ref.invalidate(appDnsProvider(widget.uuid));
    ref.invalidate(appSecurityProvider);
    ref.invalidate(appServersProvider(widget.uuid));
    refreshSections(ref, ResourceRef(kind: ResourceKind.application, uuid: widget.uuid, name: ''));
    try {
      final _ = await ref.refresh(applicationProvider(widget.uuid).future);
    } catch (_) {
      // The page itself shows the error.
    }
  }

  /// The first three have a button of their own, and the rest are in a menu.
  static List<(String, String, IconData)> _sections(AppInfo app) => [
    ('logs', 'Logs', LucideIcons.scrollText),
    ('deployments', 'Deploys', LucideIcons.rocket),
    ('environment', 'Variables', LucideIcons.braces),
    ('settings', 'Settings', LucideIcons.slidersHorizontal),
    ('containers', 'Containers and usage', LucideIcons.activity),
    ('storage', 'Storage', LucideIcons.hardDrive),
    ('tasks', 'Scheduled tasks', LucideIcons.clock),
    if (app.hasPreviews) ('previews', 'Previews', LucideIcons.gitPullRequest),
    ('servers', 'Servers', LucideIcons.server),
    ('dns', 'DNS', LucideIcons.globe),
    ('security', 'Security', LucideIcons.shieldCheck),
    ('manage', 'Tags, move and delete', LucideIcons.wrench),
  ];

  Widget _shortcuts(AppInfo app, ResourceRef resource) {
    final all = _sections(app);
    return ShortcutBar([
      for (final (i, (id, label, icon)) in all.take(3).indexed) ...[
        Shortcut(label, icon, () => _open(id)),
        if (i == 0) Shortcut('Console', LucideIcons.squareTerminal, () => openConsole(context, resource)),
      ],
      Shortcut(
        'More',
        LucideIcons.ellipsis,
        () => showActions(
          context,
          title: app.name,
          actions: [for (final (id, label, icon) in all.skip(3)) SheetAction(label, icon, () => _open(id))],
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(applicationProvider(widget.uuid));
    final app = value.value;
    if (app == null) {
      return AppPage(
        title: 'Application',
        onRefresh: _refresh,
        children: [
          AsyncView(
            value: value,
            data: (_) => const SizedBox(),
            onRetry: () => ref.invalidate(applicationProvider(widget.uuid)),
          ),
        ],
      );
    }

    final placeValue = app.environmentId == null ? null : ref.watch(appPlaceProvider(app.environmentId!));
    final serversValue = ref.watch(appServersProvider(widget.uuid));
    final place = placeValue?.value;
    final resource = ResourceRef(
      kind: ResourceKind.application,
      uuid: app.uuid,
      name: app.name,
      serverUuid: serversValue.value?.where((s) => s.primary).firstOrNull?.serverUuid,
      projectUuid: place?.projectUuid,
      environment: place?.environment,
    );
    // These two sections need the server or the project, and keep what they were first given.
    final placed = placeValue == null || placeValue.hasValue || placeValue.hasError;
    final located = placed && (serversValue.hasValue || serversValue.hasError);

    final section = _sections(app).where((s) => s.$1 == widget.tab).firstOrNull;
    final tab = section?.$1;
    final actions = AppActions(context, ref, app);
    final notice = RedeployNotice.needed(ref, app.uuid);

    final body = tab == 'logs' ? RuntimeLogsView(resource) : null;
    final content = switch (tab) {
      'deployments' => [DeploymentsTab(app)],
      'environment' => [EnvVarsSection(resource)],
      'settings' => [SettingsIndex(app)],
      'storage' => [StoragesSection(resource)],
      'tasks' => [ScheduledTasksSection(resource)],
      'previews' => [PreviewsTab(app)],
      'containers' => [if (located) ContainersSection(resource) else const SkeletonList()],
      'servers' => [ServersTab(app)],
      'dns' => [DnsTab(app)],
      'security' => [SecurityTab(app)],
      'manage' =>
        located
            ? [TagsSection(resource), ResourceOperationsSection(resource), DangerSection(resource)]
            : [const SkeletonList()],
      _ => [_shortcuts(app, resource), OverviewTab(app, place: place, onTab: _open)],
    };

    return AppPage(
      title: section == null ? app.name : _titles[tab] ?? section.$2,
      leading: section == null ? AppLogo(app.name, sites: app.allDomains, size: 36) : null,
      subtitle: section == null ? _Subtitle(app, place) : Text(app.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      actions: [
        if (section == null) ...[
          FavouriteButton(app.uuid),
          AppIconButton(LucideIcons.ellipsisVertical, label: 'More actions', onPressed: actions.menu),
        ],
      ],
      bottomBar: section == null || tab == 'deployments' ? actions.bar() : null,
      onRefresh: _refresh,
      body: body,
      notices: [
        if (value.hasError)
          Callout(
            '${errorText(value.error!)} Showing what was loaded before.',
            tone: Tone.warning,
            action: AppButton('Try again', onPressed: _refresh),
          ),
        if (notice) RedeployNotice(app),
      ],
      children: body != null ? null : content,
    );
  }
}

/// Full names, for the top of a page.
const _titles = {
  'deployments': 'Deployments',
  'environment': 'Environment variables',
  'containers': 'Containers',
  'manage': 'Manage',
};

/// Status, then the project and environment. When there is little room the project is cut first,
/// because production or staging is what you need to see before you deploy or stop.
class _Subtitle extends StatelessWidget {
  const _Subtitle(this.app, this.place);
  final AppInfo app;
  final AppPlace? place;

  @override
  Widget build(BuildContext context) {
    final p = place;
    Widget text(String s) => Text(s, maxLines: 1, overflow: TextOverflow.ellipsis);
    return LayoutBuilder(
      builder: (context, size) => Row(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: size.maxWidth * (p == null ? 1 : 0.6)),
            child: StatusBadge(ResourceStatus.parse(app.status), small: true),
          ),
          if (p != null)
            Expanded(
              child: LayoutBuilder(
                builder: (context, rest) => Row(
                  children: [
                    Flexible(child: text('  ·  ${p.project}')),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: rest.maxWidth),
                      child: text(' / ${p.environment}'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
