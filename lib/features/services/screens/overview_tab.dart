import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../../ask/data/subject.dart';
import '../../ask/widgets/ask_card.dart';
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
        SummaryCard(
          tone: service.status.tone,
          pulse: service.status.changing,
          title: service.status.label,
          text: service.parts.isEmpty
              ? 'No parts yet'
              : '${service.parts.where((p) => p.status.running).length} of ${count(service.parts.length, 'part')} running',
          shares: service.parts.length < 2
              ? const []
              : [
                  for (final tone in [Tone.success, Tone.warning, Tone.neutral, Tone.error])
                    (tone, service.parts.where((p) => p.status.tone == tone).length),
                ],
          links: [
            for (final l in service.links)
              SummaryLink(l.replaceFirst(RegExp('^https?://'), ''), () => openLink(context, l)),
          ],
          metrics: [
            if (service.applications.isNotEmpty) Metric('Applications', service.applications.length),
            if (service.databases.isNotEmpty) Metric('Databases', service.databases.length),
          ],
        ),
        AskCard(AskSubject(SubjectKind.service, service.uuid, service.name)),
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
        if (place?.projectUuid != null && place?.environment != null || place?.serverUuid != null)
          AppSection(
            title: 'Where it runs',
            padded: false,
            child: AppRows(
              children: [
                if (place?.projectUuid case final project? when place?.environment != null) ...[
                  FactRow(
                    LucideIcons.folder,
                    'Project',
                    place!.project ?? 'Project',
                    onTap: () => context.push(Routes.environment(project, place!.environment!)),
                  ),
                  FactRow(LucideIcons.layers, 'Environment', place!.environment!),
                ],
                if (place?.serverUuid case final server?)
                  FactRow(
                    LucideIcons.server,
                    'Server',
                    service.server?['name']?.toString() ?? 'Server',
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
