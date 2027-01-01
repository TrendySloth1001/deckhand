import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/json.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/items.dart';
import '../data/server.dart';
import '../data/servers_repository.dart';

class DestinationRow extends ConsumerWidget {
  const DestinationRow(this.destination, {super.key, this.showServer = false});
  final Json destination;
  final bool showServer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final server = showServer
        ? ref.watch(serversProvider).value?.where((s) => s.uuid == destination.str('server_uuid')).firstOrNull
        : null;
    return AppRow(
      title: destination.str('name') ?? 'Destination',
      leading: const RowIcon(LucideIcons.network),
      subtitle: Text(
        [destination.str('network') ?? '', if (server != null) 'on ${server.name}'].join(' '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => context.push('${Routes.settings('destinations')}/${destination.str('uuid')}'),
    );
  }
}

/// Makes a Docker network that resources can join. Asks for the server when [server] is not given.
Future<void> createDestination(BuildContext context, WidgetRef ref, {Server? server}) async {
  var servers = server == null ? const <Server>[] : [server];
  if (server == null) {
    final ok = await runAction(context, () async => servers = await ref.read(serversProvider.future));
    if (!ok || !context.mounted) return;
    if (servers.isEmpty) return toast(context, 'Add a server first.');
  }
  final swarm = server?.settings.boolean('is_swarm_manager') == true;
  final done = await showFormSheet(
    context,
    title: 'New destination',
    saveLabel: 'Create',
    changesOnly: false,
    initial: {if (servers.length == 1) 'server': servers.first.uuid},
    fields: [
      if (server == null)
        FieldSpec(
          'server',
          'Server',
          kind: FieldKind.select,
          required: true,
          options: [for (final s in servers) Option(s.uuid, s.name)],
        ),
      FieldSpec(
        'network',
        'Docker network',
        required: true,
        hint: 'my-network',
        help: swarm ? null : 'Coolify creates this network. Use a name that is not on the server yet.',
        validate: (v) => v is String && !RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]*$').hasMatch(v)
            ? 'Use only letters, numbers, dots, dashes and underscores.'
            : null,
      ),
      const FieldSpec('name', 'Name', help: 'Leave empty to use the server and network name.'),
    ],
    onSave: (values) => ref.createItem(ItemKind.destination, {
      'network': values['network'],
      if (values['name'] != null) 'name': values['name'],
      if (swarm) 'type': 'swarm',
    }, path: '/servers/${server?.uuid ?? values['server']}/destinations'),
  );
  if (done && context.mounted) toast(context, 'Created', tone: Tone.success);
}
