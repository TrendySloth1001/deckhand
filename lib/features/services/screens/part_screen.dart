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
import 'part_details_tab.dart';
import 'part_restore_tab.dart';

/// One application or database of a service.
class PartScreen extends ConsumerStatefulWidget {
  const PartScreen({super.key, required this.part, this.tab});
  final PartKey part;
  final String? tab;

  @override
  ConsumerState<PartScreen> createState() => _PartScreenState();
}

class _PartScreenState extends ConsumerState<PartScreen> {
  late final _tabs = [
    const AppTab('details', 'Details'),
    const AppTab('logs', 'Logs'),
    if (widget.part.database) const AppTab('restore', 'Restore'),
  ];
  late String _tab = _tabs.any((t) => t.id == widget.tab) ? widget.tab! : 'details';

  @override
  Widget build(BuildContext context) {
    final provider = servicePartProvider(widget.part);
    final value = ref.watch(provider);
    final part = value.value;
    final service = ref.watch(serviceProvider(widget.part.service)).value;
    final place = ref.watch(servicePlaceProvider(widget.part.service)).value;
    final resource =
        service?.ref(place) ?? ResourceRef(kind: ResourceKind.service, uuid: widget.part.service, name: 'Service');
    final logs = part != null && _tab == 'logs';
    final actions = part == null ? null : PartActions(context, ref, part);

    return AppPage(
      title: part?.name ?? (widget.part.database ? 'Database' : 'Application'),
      subtitle: part == null ? null : ServiceStatusLine(part.status, place),
      actions: [
        if (part != null)
          MoreButton(
            () => actions!.menu(
              openTerminal: part.status.running && resource.serverUuid != null
                  ? () => context.push(Routes.shell(resource.serverUuid!, container: part.containerName))
                  : null,
            ),
          ),
      ],
      tabs: AppTabs(tabs: _tabs, selected: _tab, onSelect: (t) => setState(() => _tab = t)),
      bottomBar: actions?.bar(),
      onRefresh: () => ref.refresh(provider.future),
      body: logs ? RuntimeLogsView(resource, subPath: widget.part.subPath, containerName: part.containerName) : null,
      children: logs
          ? null
          : [
              AsyncView(
                value: value,
                onRetry: () => ref.invalidate(provider),
                data: (p) => _tab == 'restore' ? PartRestoreTab(p) : PartDetailsTab(p, service),
              ),
            ],
    );
  }
}
