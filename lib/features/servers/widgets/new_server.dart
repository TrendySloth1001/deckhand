import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/cloud.dart';
import '../data/items.dart';
import '../data/server.dart';
import '../data/servers_repository.dart';
import 'common.dart';

/// Asks how to add a server, and goes there.
Future<void> chooseNewServer(BuildContext context, WidgetRef ref) => showActions(
  context,
  title: 'New server',
  actions: [
    SheetAction(
      'IP address or domain',
      LucideIcons.server,
      () => _connectServer(context, ref),
      help: 'Connect a server you already have over SSH.',
    ),
    for (final p in CloudProvider.values)
      SheetAction(p.label, LucideIcons.cloud, () => context.push('/servers/new/${p.name}'), help: p.about),
  ],
);

Future<void> _connectServer(BuildContext context, WidgetRef ref) async {
  List<Option<Object>> keys = const [];
  final loaded = await runAction(
    context,
    () async => keys = keyOptions(await ref.read(itemsProvider(ItemKind.key).future)),
  );
  if (!loaded || !context.mounted) return;
  if (keys.isEmpty) return _offerKey(context);
  String? uuid;
  var checked = false;
  final ok = await showFormSheet(
    context,
    title: 'Connect a server',
    subtitle: 'Add a Linux server using its SSH details.',
    saveLabel: 'Add server',
    changesOnly: false,
    initial: {
      'user': 'root',
      'port': 22,
      'server_role': 'both',
      'instant_validate': true,
      if (keys.length == 1) 'private_key_uuid': keys.first.value,
    },
    fields: [
      const FieldSpec('ip', 'IP address or domain', required: true, hint: 'server.example.com'),
      FieldSpec('private_key_uuid', 'Private key', kind: FieldKind.select, options: keys, required: true),
      const FieldSpec('name', 'Name', help: 'Leave empty for a made-up name.'),
      const FieldSpec('description', 'Description'),
      const FieldSpec('user', 'User', required: true, help: 'Users other than root are experimental.'),
      numberField('port', 'Port', max: 65535),
      const FieldSpec('server_role', 'Server role', kind: FieldKind.select, options: serverRoles),
      const FieldSpec(
        'proxy_type',
        'Proxy',
        kind: FieldKind.select,
        options: proxyTypes,
        help: 'Traefik if you choose nothing.',
      ),
      const FieldSpec(
        'ssh_host_key',
        'SSH host key',
        kind: FieldKind.code,
        help: 'Optional. If empty, Coolify trusts the key that the server sends first.',
      ),
      const FieldSpec('instant_validate', 'Check the connection now', kind: FieldKind.toggle),
    ],
    onSave: (values) async {
      checked = values['instant_validate'] == true;
      uuid = await ref.read(serversRepositoryProvider).create({
        for (final v in values.entries)
          if (v.value != null) v.key: v.value,
      });
    },
  );
  if (!ok || uuid == null || !context.mounted) return;
  ref.invalidate(serversProvider);
  toast(
    context,
    checked ? 'Added. Coolify is checking it now.' : 'Added. Validate it before you use it.',
    tone: Tone.success,
  );
  context.push(Routes.server(uuid!));
}

Future<void> _offerKey(BuildContext context) async {
  final ok = await confirmAction(
    context,
    title: 'Add a private key first',
    text: 'Coolify signs in to servers with an SSH key, and there is none yet.',
    button: 'Open private keys',
  );
  if (ok != null && context.mounted) context.push(Routes.settings('private-keys'));
}
