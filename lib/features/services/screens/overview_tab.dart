import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/service.dart';
import '../widgets/part_row.dart';
import '../widgets/stack.dart';

class ServiceOverviewTab extends StatelessWidget {
  const ServiceOverviewTab(this.service, this.place, {super.key});
  final Service service;
  final ServicePlace? place;

  @override
  Widget build(BuildContext context) {
    final troubled = service.troubled;
    // When all of it is stopped, the status already says so.
    final partly = troubled.isNotEmpty && service.parts.any((p) => p.status.running);
    return SectionStack(
      children: [
        if (!service.serverReachable)
          const Callout("Coolify can't reach the server, so these statuses may be old.", tone: Tone.warning),
        if (partly)
          Callout(
            [for (final p in troubled) '${p.name}: ${p.status.label.toLowerCase()}'].join('\n'),
            title: '${count(troubled.length, 'part needs', 'parts need')} attention',
            tone: Tone.warning,
            action: troubled.length == 1
                ? AppButton('Open ${troubled.single.name}', onPressed: () => context.push(troubled.single.key.route))
                : null,
          ),
        if (service.parts.isEmpty)
          const AppSection(
            title: 'Parts',
            child: EmptyState(
              icon: LucideIcons.boxes,
              title: 'No parts',
              text: 'The compose file has no applications or databases. Add them in the Compose tab.',
            ),
          )
        else
          AppGrid(
            minWidth: 420,
            children: [
              if (service.applications.isNotEmpty) _list('Applications', service.applications),
              if (service.databases.isNotEmpty) _list('Databases', service.databases),
            ],
          ),
        if (service.links.isNotEmpty)
          AppSection(
            title: 'Links',
            padded: false,
            child: AppRows(
              children: [
                for (final l in service.links)
                  AppRow(
                    title: l,
                    leading: const RowIcon(LucideIcons.globe),
                    trailing: Icon(LucideIcons.externalLink, size: 15, color: context.c.fgFaint),
                    chevron: false,
                    onTap: () => openLink(context, l),
                  ),
              ],
            ),
          ),
        if (place?.projectUuid != null && place?.environment != null || place?.serverUuid != null)
          AppSection(
            title: 'Location',
            padded: false,
            child: AppRows(
              children: [
                if (place?.projectUuid case final project? when place?.environment != null)
                  AppRow(
                    title: '${place!.project ?? 'Project'} / ${place!.environment}',
                    leading: const RowIcon(LucideIcons.folder),
                    onTap: () => context.push(Routes.environment(project, place!.environment!)),
                  ),
                if (place?.serverUuid case final server?)
                  AppRow(
                    title: service.server?['name']?.toString() ?? 'Server',
                    leading: const RowIcon(LucideIcons.server),
                    onTap: () => context.push(Routes.server(server)),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _list(String title, List<ServicePart> parts) => AppSection(
    title: title,
    padded: false,
    child: AppRows(children: [for (final p in parts) PartRow(p)]),
  );
}
