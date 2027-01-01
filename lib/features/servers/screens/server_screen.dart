import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/items.dart';
import '../data/server.dart';
import '../data/servers_repository.dart';
import '../data/system_specs.dart';
import 'tabs/cleanup_tab.dart';
import 'tabs/destinations_tab.dart';
import 'tabs/domains_tab.dart';
import 'tabs/log_drains_tab.dart';
import 'tabs/manage_tab.dart';
import 'tabs/overview_tab.dart';
import 'tabs/proxy_tab.dart';
import 'tabs/registries_tab.dart';
import 'tabs/resources_tab.dart';
import 'tabs/security_tab.dart';
import 'tabs/sentinel_tab.dart';
import 'tabs/settings_tab.dart';
import 'tabs/system_tab.dart';
import 'tabs/tunnel_tab.dart';

const _tabs = [
  AppTab('overview', 'Overview'),
  AppTab('system', 'System'),
  AppTab('resources', 'Resources'),
  AppTab('proxy', 'Proxy'),
  AppTab('cleanup', 'Docker cleanup'),
  AppTab('sentinel', 'Sentinel'),
  AppTab('settings', 'Settings'),
  AppTab('security', 'Security'),
  AppTab('tunnel', 'Cloudflare tunnel'),
  AppTab('drains', 'Log drains'),
  AppTab('registries', 'Registries'),
  AppTab('destinations', 'Destinations'),
  AppTab('domains', 'Domains'),
  AppTab('manage', 'Manage'),
];

class ServerScreen extends ConsumerStatefulWidget {
  const ServerScreen(this.uuid, {super.key, this.tab});
  final String uuid;
  final String? tab;
  @override
  ConsumerState<ServerScreen> createState() => _ServerScreenState();
}

class _ServerScreenState extends ConsumerState<ServerScreen> {
  late String _tab = _known(widget.tab);

  static String _known(String? id) => _tabs.any((t) => t.id == id) ? id! : _tabs.first.id;

  @override
  void didUpdateWidget(ServerScreen old) {
    super.didUpdateWidget(old);
    if (old.tab != widget.tab) _tab = _known(widget.tab);
  }

  Future<void> _refresh() async {
    final uuid = widget.uuid;
    final more = switch (_tab) {
      'resources' => serverResourcesProvider(uuid).future,
      'proxy' => serverPartProvider((uuid, ServerPart.proxy)).future,
      'cleanup' => cleanupRunsProvider(uuid).future,
      'sentinel' => serverPartProvider((uuid, ServerPart.sentinel)).future,
      'security' => serverPartProvider((uuid, ServerPart.scanning)).future,
      'tunnel' => serverPartProvider((uuid, ServerPart.tunnel)).future,
      'drains' => serverPartProvider((uuid, ServerPart.drains)).future,
      'registries' => serverPartProvider((uuid, ServerPart.registries)).future,
      'destinations' => serverDestinationsProvider(uuid).future,
      'domains' => serverDomainsProvider(uuid).future,
      'manage' => serverPartProvider((uuid, ServerPart.transfer)).future,
      _ => null,
    };
    if (_tab == 'system') ref.invalidate(systemSpecsProvider(uuid));
    if (_tab == 'cleanup') ref.invalidate(serverPartProvider((uuid, ServerPart.cleanup)));
    await Future.wait([ref.refresh(serverProvider(uuid).future), if (more != null) ref.refresh(more)]);
  }

  Widget _content(Server s) => switch (_tab) {
    'system' => SystemTab(s),
    'resources' => ResourcesTab(s),
    'proxy' => ProxyTab(s),
    'cleanup' => CleanupTab(s),
    'sentinel' => SentinelTab(s),
    'settings' => SettingsTab(s),
    'security' => SecurityTab(s),
    'tunnel' => TunnelTab(s),
    'drains' => LogDrainsTab(s),
    'registries' => RegistriesTab(s),
    'destinations' => DestinationsTab(s),
    'domains' => DomainsTab(s),
    'manage' => ManageTab(s),
    _ => OverviewTab(s),
  };

  @override
  Widget build(BuildContext context) {
    final server = ref.watch(serverProvider(widget.uuid));
    return AppPage(
      title: server.value?.name ?? 'Server',
      subtitle: server.value == null ? null : Text(server.value!.ip),
      actions: [AppIconButton(LucideIcons.terminal, label: 'Terminal', onPressed: () => context.push(Routes.terminal))],
      tabs: AppTabs(tabs: _tabs, selected: _tab, onSelect: (t) => setState(() => _tab = t)),
      onRefresh: _refresh,
      children: [
        AsyncView(
          value: server,
          onRetry: () => ref.invalidate(serverProvider(widget.uuid)),
          data: (s) => KeyedSubtree(key: ValueKey(_tab), child: _content(s)),
        ),
      ],
    );
  }
}
