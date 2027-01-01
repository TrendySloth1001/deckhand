import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/json.dart';
import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/part_fields.dart';
import '../data/repository.dart';
import '../data/service.dart';
import '../widgets/domain_conflict.dart';
import '../widgets/stack.dart';

class PartDetailsTab extends ConsumerWidget {
  const PartDetailsTab(this.part, this.service, {super.key});
  final ServicePart part;
  final Service? service;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final json = part.json;
    final repo = ref.read(servicesProvider);
    Future<void> save(Map<String, Object?> changes) async {
      await repo.updatePart(part.key, changes);
      reloadService(ref, part.key.service);
    }

    Future<void> saveDomains(Map<String, Object?> changes) async {
      final body = domainChanges(changes);
      await saveWithConflictCheck(context, ({bool force = false}) => repo.updatePart(part.key, body, force: force));
      reloadService(ref, part.key.service);
    }

    const redeploy = 'Saved. Redeploy this part to use it.';
    final advanced = part.isDatabase ? databaseAdvancedFields : applicationAdvancedFields;
    return SectionStack(
      children: [
        if (part.notInCompose)
          const Callout(
            'This part is no longer in the compose file. Add it back to use it again, or delete it on the website.',
            tone: Tone.warning,
          ),
        if (part.hitRestartLimit)
          const Callout(
            'Coolify stopped this part because it restarted too often. Look at its logs before you start it again.',
            tone: Tone.warning,
          ),
        AppGrid(
          minWidth: 420,
          children: [
            EditableSection(
              title: 'Details',
              fields: detailFields(imageRequired: part.isDatabase || part.image != null),
              values: {
                for (final k in const ['human_name', 'description', 'image']) k: json.str(k),
              },
              savedText: redeploy,
              onSave: save,
            ),
            if (part.isDatabase)
              EditableSection(
                title: 'Public access',
                fields: publicFields,
                values: {
                  'is_public': part.isPublic,
                  'public_port': json.integer('public_port'),
                  'public_port_timeout': json.integer('public_port_timeout'),
                },
                onSave: save,
                footer: _publicAddress(),
              )
            else
              EditableSection(
                title: 'Domains',
                fields: domainFields,
                values: domainValues(part),
                savedText: redeploy,
                onSave: saveDomains,
              ),
            EditableSection(
              title: 'Advanced',
              fields: advanced,
              values: {
                for (final f in advanced)
                  f.key: switch (f.kind) {
                    FieldKind.toggle => json.boolean(f.key),
                    FieldKind.number => json.integer(f.key),
                    _ => json.str(f.key),
                  },
              },
              savedText: redeploy,
              onSave: save,
            ),
            AppSection(
              title: 'Service',
              padded: false,
              child: AppRows(
                children: [
                  DetailRow('Name in the compose file', part.composeName, copyable: true),
                  DetailRow('Container', part.containerName, copyable: true),
                  DetailRow('Last online', timeAgo(json.date('last_online_at'))),
                  AppRow(
                    title: 'Storage and volume backups',
                    subtitle: const Text('Kept with the whole service'),
                    onTap: () => context.push(Routes.service(part.key.service, tab: 'storage')),
                  ),
                  AppRow(
                    title: 'Environment variables',
                    subtitle: const Text('Shared by all parts of the service'),
                    onTap: () => context.push(Routes.service(part.key.service, tab: 'environment')),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget? _publicAddress() {
    final ip = service?.server?.str('ip'), port = part.json.integer('public_port');
    // Coolify's own server goes by a name that only works inside Docker.
    if (!part.isPublic || ip == null || port == null || ip == 'host.docker.internal') return null;
    return DetailRow('Public address', '$ip:$port', copyable: true);
  }
}
