import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/repository.dart';
import '../data/service.dart';
import '../widgets/stack.dart';

const _details = [FieldSpec('name', 'Name', required: true, validate: _name), FieldSpec('description', 'Description')];

String? _name(Object? v) => v is String && v.length < 3 ? 'Use at least 3 characters.' : null;

const _network = [
  FieldSpec(
    'connect_to_docker_network',
    'Predefined network',
    kind: FieldKind.select,
    help: "Whether this stack joins Coolify's predefined network, so that other resources can reach it by name.",
    options: [Option(false, 'Stack network only'), Option(true, 'Also the predefined Coolify network')],
  ),
];

const _advanced = [
  FieldSpec(
    'is_container_label_escape_enabled',
    'Escape special characters in labels',
    kind: FieldKind.toggle,
    help: r'A $ in a label is saved as $$. Turn this off to use environment variables inside labels.',
    emptyText: 'Unknown',
  ),
  FieldSpec(
    'include_coolify_default_variables',
    'Add Coolify variables',
    kind: FieldKind.toggle,
    help: 'Adds COOLIFY_URL, COOLIFY_FQDN and the other predefined variables. Needs a team admin.',
    emptyText: 'Unknown',
  ),
  FieldSpec(
    'redact_all_env_values_in_logs',
    'Hide all variable values in logs',
    kind: FieldKind.toggle,
    help: 'When off, only the values of locked variables are hidden. Needs a team admin.',
    emptyText: 'Unknown',
  ),
];

class ServiceSettingsTab extends ConsumerWidget {
  const ServiceSettingsTab(this.service, this.place, {super.key});
  final Service service;
  final ServicePlace? place;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final json = service.json;
    Future<void> save(Map<String, Object?> changes) async {
      await ref.read(servicesProvider).update(service.uuid, changes);
      reloadService(ref, service.uuid);
    }

    Map<String, Object?> flags(List<FieldSpec> fields) => {for (final f in fields) f.key: json.boolean(f.key)};
    const restart = 'Saved. Restart the service to use it.';
    return AppGrid(
      minWidth: 420,
      children: [
        EditableSection(
          title: 'Service details',
          fields: _details,
          values: {'name': json.str('name'), 'description': json.str('description')},
          onSave: save,
        ),
        SectionStack(
          children: [
            EditableSection(
              title: 'Network',
              fields: _network,
              values: flags(_network),
              savedText: restart,
              onSave: save,
            ),
            EditableSection(
              title: 'Advanced',
              fields: _advanced,
              values: flags(_advanced),
              savedText: restart,
              onSave: save,
            ),
          ],
        ),
        AppSection(
          title: 'Resource details',
          padded: false,
          child: AppRows(
            children: [
              DetailRow('Service id', service.uuid, copyable: true),
              DetailRow('Template', json.str('service_type'), emptyText: 'Own compose file'),
              if (place?.project != null) DetailRow('Project', place!.project),
              if (place?.environment != null) DetailRow('Environment', place!.environment),
              DetailRow('Created', dateTime(json.date('created_at'))),
              DetailRow('Changed', dateTime(json.date('updated_at'))),
            ],
          ),
        ),
      ],
    );
  }
}
