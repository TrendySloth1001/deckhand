import 'package:flutter/material.dart';

import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/service.dart';

/// Logs belong to one container, so a part is chosen first.
class ServiceLogsTab extends StatefulWidget {
  const ServiceLogsTab(this.service, this.resource, {super.key});
  final Service service;
  final ResourceRef resource;

  @override
  State<ServiceLogsTab> createState() => _ServiceLogsTabState();
}

class _ServiceLogsTabState extends State<ServiceLogsTab> {
  PartKey? _chosen;

  @override
  Widget build(BuildContext context) {
    final parts = widget.service.parts;
    if (parts.isEmpty) {
      return const EmptyState(icon: LucideIcons.boxes, title: 'No parts', text: 'There is nothing to show logs for.');
    }
    final part =
        parts.where((p) => p.key == _chosen).firstOrNull ??
        parts.where((p) => p.status.running).firstOrNull ??
        parts.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (parts.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: AppSelect<PartKey>(
              label: null,
              value: part.key,
              options: [
                for (final p in parts)
                  Option(
                    p.key,
                    p.name,
                    help: p.status.label,
                    icon: p.isDatabase ? LucideIcons.database : LucideIcons.box,
                  ),
              ],
              // Kept even if it was the default, so the choice doesn't move when a status changes.
              onChanged: (k) => setState(() => _chosen = k),
            ),
          ),
        Expanded(
          child: RuntimeLogsView(
            widget.resource,
            key: ValueKey(part.key),
            subPath: part.key.subPath,
            containerName: part.containerName,
          ),
        ),
      ],
    );
  }
}
