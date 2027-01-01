import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/api/json.dart';
import '../../../../core/router.dart';
import '../../../../ui/ui.dart';
import '../../data/items.dart';
import '../../data/server.dart';
import '../../data/servers_repository.dart';
import '../../widgets/common.dart';

class SettingsTab extends ConsumerWidget {
  const SettingsTab(this.server, {super.key});
  final Server server;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final keys = ref.watch(itemsProvider(ItemKind.key)).value ?? const <Json>[];
    final key = keys.where((k) => k['id'] != null && k['id'] == server.json['private_key_id']).firstOrNull;
    final values = {...server.json, ...server.settings, 'private_key_uuid': key?.str('uuid')};

    Widget section(String title, List<FieldSpec> fields, {String saved = 'Saved'}) => EditableSection(
      title: title,
      values: values,
      savedText: saved,
      fields: fields,
      onSave: (changes) async {
        await ref.read(serversRepositoryProvider).update(server.uuid, changes);
        ref.invalidateServer(server.uuid);
      },
    );

    final swarm =
        server.settings.boolean('is_swarm_manager') == true || server.settings.boolean('is_swarm_worker') == true;
    return SectionStack([
      AppGrid(
        minWidth: 440,
        children: [
          section('General', const [
            FieldSpec('name', 'Name', required: true),
            FieldSpec('description', 'Description'),
            FieldSpec(
              'server_timezone',
              'Server time zone',
              required: true,
              hint: 'Europe/Berlin',
              help: 'Used for backups, schedules and times shown.',
            ),
            FieldSpec(
              'wildcard_domain',
              'Wildcard domain',
              hint: 'https://example.com',
              help: 'New resources can get a subdomain of it.',
            ),
            FieldSpec(
              'public_ipv4',
              'Public IPv4',
              help: 'Set this when Coolify uses a private address. DNS checks use it.',
            ),
            FieldSpec(
              'public_ipv6',
              'Public IPv6',
              help: 'Set this when Coolify uses a private address. DNS checks use it.',
            ),
          ]),
          section('Connection', saved: 'Saved. Validate the server to check it.', [
            const FieldSpec('ip', 'IP address or domain', required: true, copyable: true),
            const FieldSpec('user', 'SSH user', required: true),
            numberField('port', 'SSH port', max: 65535),
            FieldSpec(
              'private_key_uuid',
              'Private key',
              kind: FieldKind.select,
              options: keyOptions(keys),
              emptyText: 'Not known',
            ),
            numberField('connection_timeout', 'Connection timeout (seconds)', max: 300),
          ]),
          section('Server role', const [
            FieldSpec(
              'server_role',
              'Role',
              kind: FieldKind.select,
              options: serverRoles,
              help: 'Builds use a lot of CPU and memory, and can slow down what runs on the same server.',
            ),
          ]),
          section('Builds', [
            numberField('concurrent_builds', 'Concurrent builds', help: 'How many deployments build at the same time.'),
            numberField('dynamic_timeout', 'Deployment timeout (seconds)'),
            numberField(
              'deployment_queue_limit',
              'Queue limit',
              help: 'New deployments are refused when this many wait.',
            ),
          ]),
          section('Disk usage', [
            const FieldSpec('server_disk_usage_check_frequency', 'Check frequency', required: true, help: cronHelp),
            numberField('server_disk_usage_notification_threshold', 'Notification threshold (%)', max: 100),
            numberField(
              'server_disk_usage_notification_interval_hours',
              'Notification interval (hours)',
              max: 720,
              help: 'The least time between two notifications.',
            ),
          ]),
          section('Backups', const [
            FieldSpec(
              'backup_compression_cpu_percentage',
              'Backup compression CPU',
              kind: FieldKind.select,
              options: [Option(25, '25%'), Option(50, '50%'), Option(75, '75%'), Option(100, '100%')],
              help: 'How much CPU compressing a volume backup may use.',
            ),
          ]),
        ],
      ),
      if (swarm)
        AppSection(
          title: 'Docker Swarm',
          subtitle: 'Deprecated, and can only be changed on the website.',
          padded: false,
          child: AppRows(
            children: [
              for (final (k, label) in const [('is_swarm_manager', 'Manager'), ('is_swarm_worker', 'Worker')])
                DetailRow(label, server.settings.boolean(k) == true ? 'On' : 'Off'),
            ],
          ),
        ),
      AppSection(
        padded: false,
        child: AppRows(
          children: [
            AppRow(
              title: 'Shared variables',
              subtitle: const Text('Variables for everything on this server'),
              leading: const RowIcon(LucideIcons.variable),
              onTap: () => context.push(Routes.settings('shared-variables')),
            ),
            AppRow(
              title: 'Private keys',
              leading: const RowIcon(LucideIcons.keyRound),
              onTap: () => context.push(Routes.settings('private-keys')),
            ),
          ],
        ),
      ),
    ]);
  }
}
