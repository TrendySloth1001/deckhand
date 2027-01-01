import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

class ApplicationScreen extends ConsumerStatefulWidget {
  const ApplicationScreen(this.uuid, {super.key, this.tab});
  final String uuid;
  final String? tab;

  @override
  ConsumerState<ApplicationScreen> createState() => _ApplicationScreenState();
}

class _ApplicationScreenState extends ConsumerState<ApplicationScreen> {
  late String _tab = widget.tab ?? 'overview';

  @override
  void didUpdateWidget(ApplicationScreen old) {
    super.didUpdateWidget(old);
    if (widget.tab != old.tab) _tab = widget.tab ?? 'overview';
  }

  void _select(String tab) {
    // All tabs share one scrolling page, so a new tab would otherwise open halfway down.
    final scroll = PrimaryScrollController.maybeOf(context);
    if (scroll != null && scroll.hasClients) scroll.jumpTo(0);
    setState(() => _tab = tab);
  }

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

  static List<AppTab> _tabs(AppInfo app) => [
    const AppTab('overview', 'Overview'),
    const AppTab('deployments', 'Deployments'),
    const AppTab('logs', 'Logs'),
    const AppTab('environment', 'Environment'),
    const AppTab('settings', 'Settings'),
    const AppTab('storage', 'Storage'),
    const AppTab('tasks', 'Tasks'),
    if (app.hasPreviews) const AppTab('previews', 'Previews'),
    const AppTab('containers', 'Containers'),
    const AppTab('servers', 'Servers'),
    const AppTab('dns', 'DNS'),
    const AppTab('security', 'Security'),
    const AppTab('manage', 'Manage'),
  ];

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

    final tabs = _tabs(app);
    final tab = tabs.any((t) => t.id == _tab) ? _tab : 'overview';
    final actions = AppActions(context, ref, app);
    final notice = RedeployNotice.needed(ref, app.uuid);

    final body = tab == 'logs' ? RuntimeLogsView(resource) : null;
    final content = switch (tab) {
      'overview' => [OverviewTab(app, place: place, onTab: _select)],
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
      _ => const <Widget>[],
    };

    return AppPage(
      title: app.name,
      subtitle: _Subtitle(app, place),
      actions: [AppIconButton(LucideIcons.ellipsisVertical, label: 'More actions', onPressed: actions.menu)],
      tabs: AppTabs(tabs: tabs, selected: tab, onSelect: _select),
      bottomBar: actions.bar(),
      onRefresh: _refresh,
      body: body,
      children: body != null
          ? null
          : [
              if (value.hasError)
                Callout(
                  '${errorText(value.error!)} Showing what was loaded before.',
                  tone: Tone.warning,
                  action: AppButton('Try again', onPressed: _refresh),
                ),
              if (notice) RedeployNotice(app),
              ...content,
            ],
    );
  }
}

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
