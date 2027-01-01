import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/repository.dart';
import '../data/service.dart';
import '../widgets/action_bar.dart';
import '../widgets/header.dart';
import '../widgets/stack.dart';
import 'compose_tab.dart';
import 'logs_tab.dart';
import 'overview_tab.dart';
import 'settings_tab.dart';

const _tabs = [
  AppTab('overview', 'Overview'),
  AppTab('logs', 'Logs'),
  AppTab('environment', 'Environment'),
  AppTab('compose', 'Compose'),
  AppTab('settings', 'Settings'),
  AppTab('storage', 'Storage'),
  AppTab('tasks', 'Tasks'),
  AppTab('containers', 'Containers'),
  AppTab('manage', 'Manage'),
];

class ServiceScreen extends ConsumerStatefulWidget {
  const ServiceScreen({super.key, required this.uuid, this.tab});
  final String uuid;
  final String? tab;

  @override
  ConsumerState<ServiceScreen> createState() => _ServiceScreenState();
}

class _ServiceScreenState extends ConsumerState<ServiceScreen> {
  late String _tab = _known(widget.tab);

  static String _known(String? id) => _tabs.any((t) => t.id == id) ? id! : _tabs.first.id;

  @override
  void didUpdateWidget(ServiceScreen old) {
    super.didUpdateWidget(old);
    if (old.tab != widget.tab || old.uuid != widget.uuid) _tab = _known(widget.tab);
  }

  @override
  Widget build(BuildContext context) {
    final provider = serviceProvider(widget.uuid);
    final value = ref.watch(provider);
    final service = value.value;
    final place = ref.watch(servicePlaceProvider(widget.uuid)).value;
    final resource = service?.ref(place);
    final logs = service != null && _tab == 'logs';
    final actions = service == null ? null : ServiceActions(context, ref, service);

    return AppPage(
      title: service?.name ?? 'Service',
      subtitle: service == null ? null : ServiceStatusLine(service.status, place),
      leading: service == null ? null : LogoById(service.uuid, service.name, size: 36),
      actions: [if (resource != null) ConsoleButton(resource), if (actions != null) MoreButton(actions.menu)],
      tabs: AppTabs(tabs: _tabs, selected: _tab, onSelect: (t) => setState(() => _tab = t)),
      bottomBar: actions?.bar(),
      onRefresh: () {
        if (resource != null) refreshSections(ref, resource);
        return ref.refresh(provider.future);
      },
      body: logs ? ServiceLogsTab(service, resource!) : null,
      children: logs
          ? null
          : [
              AsyncView(
                value: value,
                onRetry: () => ref.invalidate(provider),
                data: (s) => _content(s, place, resource!),
              ),
            ],
    );
  }

  Widget _content(Service service, ServicePlace? place, ResourceRef resource) => switch (_tab) {
    'environment' => EnvVarsSection(resource),
    'compose' => ServiceComposeTab(service),
    'settings' => ServiceSettingsTab(service, place),
    'storage' => StoragesSection(resource),
    'tasks' => ScheduledTasksSection(resource),
    'containers' => ContainersSection(resource),
    'manage' => SectionStack(
      children: [
        AppSection(
          title: 'Security and DNS',
          padded: false,
          child: AppRows(
            children: [
              AppRow(
                title: 'Vulnerabilities',
                leading: const RowIcon(LucideIcons.shieldAlert),
                onTap: () => context.push(Routes.vulnerabilitiesOf('service', service.uuid)),
              ),
              AppRow(
                title: 'DNS records',
                leading: const RowIcon(LucideIcons.globe),
                onTap: () => context.push(Routes.serviceDns(service.uuid)),
              ),
            ],
          ),
        ),
        TagsSection(resource),
        ResourceOperationsSection(resource),
        DangerSection(resource),
      ],
    ),
    _ => ServiceOverviewTab(service, place),
  };
}
