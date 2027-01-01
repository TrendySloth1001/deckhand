import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/json.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/cloud.dart';
import '../data/items.dart';
import '../data/keygen.dart';
import 'destinations.dart';

/// For example "Ed25519" or "RSA 4096".
String keyTypeLabel(Json key) {
  final type = key.str('key_type')?.toLowerCase();
  return switch (type) {
    null => 'Key',
    'ed25519' => 'Ed25519',
    _ => [type.toUpperCase(), ?key.integer('key_bits')].join(' '),
  };
}

String providerLabel(String? id) => CloudProvider.values.asNameMap()[id]?.label ?? id ?? 'Provider';

const _name = FieldSpec('name', 'Name', required: true);

Future<void> createNewItem(BuildContext context, WidgetRef ref, ItemKind kind) => switch (kind) {
  ItemKind.key => showActions(
    context,
    title: 'New private key',
    actions: [
      SheetAction(
        'Generate a key',
        LucideIcons.sparkle,
        () => _generateKey(context, ref),
        help: 'An Ed25519 key, made on this phone and saved in Coolify.',
      ),
      SheetAction('Add a key you have', LucideIcons.clipboardPaste, () => _addKey(context, ref)),
    ],
  ),
  ItemKind.cloudToken => _addToken(context, ref),
  ItemKind.cloudInit => _addScript(context, ref),
  ItemKind.destination => createDestination(context, ref),
};

void _open(BuildContext context, String section, String? uuid, String done) {
  if (uuid == null || !context.mounted) return;
  toast(context, done, tone: Tone.success);
  context.push('${Routes.settings(section)}/$uuid');
}

Future<void> _generateKey(BuildContext context, WidgetRef ref) async {
  String? uuid;
  await showFormSheet(
    context,
    title: 'Generate a private key',
    saveLabel: 'Generate',
    changesOnly: false,
    fields: const [_name, FieldSpec('description', 'Description')],
    onSave: (v) async => uuid = await ref.createItem(ItemKind.key, {
      'name': v['name'],
      if (v['description'] != null) 'description': v['description'],
      'private_key': await generatePrivateKey('coolify'),
    }),
  );
  if (context.mounted) _open(context, 'private-keys', uuid, 'Generated. Add the public key to your server.');
}

Future<void> _addKey(BuildContext context, WidgetRef ref) async {
  String? uuid;
  await showFormSheet(
    context,
    title: 'Add a private key',
    saveLabel: 'Add key',
    changesOnly: false,
    fields: [_name, const FieldSpec('description', 'Description'), privateKeyField],
    onSave: (v) async => uuid = await ref.createItem(ItemKind.key, {
      for (final e in v.entries)
        if (e.value != null) e.key: e.value,
    }),
  );
  if (context.mounted) _open(context, 'private-keys', uuid, 'Key added');
}

/// Pasted over several lines, so it can't be a one-line secret field.
final privateKeyField = FieldSpec(
  'private_key',
  'Private key',
  kind: FieldKind.code,
  required: true,
  hint: '-----BEGIN OPENSSH PRIVATE KEY-----',
  help: 'Paste the whole key, with its first and last line. Keys with a passphrase do not work.',
  validate: (v) => v is String && !v.trimLeft().startsWith('-----BEGIN') ? 'This is not a private key.' : null,
);

Future<void> _addToken(BuildContext context, WidgetRef ref) async {
  String? uuid;
  await showFormSheet(
    context,
    title: 'New cloud token',
    subtitle: 'Coolify checks the token with the provider before it saves it.',
    saveLabel: 'Check and add',
    changesOnly: false,
    fields: [
      FieldSpec(
        'provider',
        'Provider',
        kind: FieldKind.select,
        required: true,
        options: [for (final p in CloudProvider.values) Option(p.name, p.label)],
      ),
      _name,
      const FieldSpec('token', 'API token', kind: FieldKind.secret, required: true),
    ],
    onSave: (v) async => uuid = await ref.createItem(ItemKind.cloudToken, v),
  );
  if (context.mounted) _open(context, 'cloud-tokens', uuid, 'Token added');
}

Future<void> _addScript(BuildContext context, WidgetRef ref) async {
  String? uuid;
  await showFormSheet(
    context,
    title: 'New cloud-init script',
    saveLabel: 'Create',
    changesOnly: false,
    fields: const [_name, scriptField],
    onSave: (v) async => uuid = await ref.createItem(ItemKind.cloudInit, v),
  );
  if (context.mounted) _open(context, 'cloud-init', uuid, 'Script saved');
}

const scriptField = FieldSpec(
  'script',
  'Script',
  kind: FieldKind.code,
  required: true,
  hint: '#cloud-config',
  help: 'Cloud-config YAML, or a script that starts with #!',
);
