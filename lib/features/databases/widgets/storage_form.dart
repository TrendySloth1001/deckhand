import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/auth/app_lock.dart';
import '../../../ui/ui.dart';
import '../data/storages.dart';

const _login = 'login', _byKey = 'key', _byPassword = 'password';

/// Opens the form for a new storage, or for [storage] when it is given. Returns its uuid once saved.
Future<String?> editStorage(BuildContext context, WidgetRef ref, StorageType type, {BackupStorage? storage}) async {
  final repository = ref.read(storageRepositoryProvider);
  // The form opens with the saved login in it.
  if (['key', 'secret'].any((k) => storage?.json.str(k)?.isNotEmpty ?? false)) {
    if (!await ref.read(appLockProvider.notifier).confirm('Edit ${storage!.name}') || !context.mounted) return null;
  }
  var keys = const <({String uuid, String name})>[];
  if (type == StorageType.sftp) {
    final ok = await runAction(context, () async => keys = await repository.loginKeys());
    if (!ok || !context.mounted) return null;
  }
  String? uuid = storage?.uuid;
  final saved = await showFormSheet(
    context,
    title: storage == null ? 'New ${type.label} storage' : 'Edit storage',
    subtitle: storage == null ? 'Coolify tries the connection after saving.' : null,
    saveLabel: storage == null ? 'Save and check' : 'Save',
    changesOnly: storage != null,
    initial: {
      if (type == StorageType.s3) ...{'region': 'us-east-1', 'use_path_style_endpoint': true},
      ...?storage?.json,
      _login: storage != null && storage.json['private_key_uuid'] == null ? _byPassword : _byKey,
    },
    fields: storageFields(type, storage: storage, keys: keys),
    onSave: (values) async {
      final body = {...values}..remove(_login);
      // Left empty, a saved key or password stays as it is.
      body.removeWhere((k, v) => v == null && k != 'description');
      if (storage != null) {
        if (body.isNotEmpty) await repository.update(storage.uuid, body);
      } else {
        uuid = await repository.create({...body, 'type': type.name});
      }
    },
  );
  return saved ? uuid : null;
}

List<FieldSpec> storageFields(
  StorageType type, {
  BackupStorage? storage,
  List<({String uuid, String name})> keys = const [],
}) {
  final isNew = storage == null, s3 = type == StorageType.s3, sftp = type == StorageType.sftp;
  // Coolify forgets the password when a private key is chosen, so there is none to keep.
  final noPassword = sftp && storage?.json['private_key_uuid'] != null;
  FieldSpec secret(String key, String label, {bool Function(Map<String, Object?>)? visibleWhen}) => FieldSpec(
    key,
    label,
    kind: FieldKind.secret,
    required: isNew || noPassword,
    emptyText: storage != null && !storage.json.containsKey(key) ? "Hidden. Your token can't read secrets." : 'Not set',
    hint: isNew || noPassword ? null : 'Leave empty to keep the saved one',
    visibleWhen: visibleWhen,
  );
  return [
    const FieldSpec('name', 'Name', required: true),
    const FieldSpec('description', 'Description'),
    FieldSpec(
      'endpoint',
      s3 ? 'Endpoint' : 'Address',
      required: true,
      copyable: true,
      hint: type.example,
      help: switch (type) {
        StorageType.s3 => null,
        StorageType.webdav => 'The address of the folder for backups.',
        _ => 'Host, port and folder. Without a folder, the login folder is used.',
      },
      validate: (v) {
        final uri = Uri.tryParse('$v');
        return uri != null && type.schemes.contains(uri.scheme) && uri.host.isNotEmpty
            ? null
            : 'Enter an address like ${type.example}';
      },
    ),
    if (s3) ...[
      const FieldSpec('bucket', 'Bucket', required: true),
      const FieldSpec('region', 'Region', required: true, help: 'Only matters for AWS. Leave it as it is for others.'),
      secret('key', 'Access key'),
      secret('secret', 'Secret key'),
      const FieldSpec(
        'use_path_style_endpoint',
        'Use path-style URLs',
        kind: FieldKind.toggle,
        help: 'Turn it off for providers that put the bucket before the address, such as Alibaba Cloud OSS.',
      ),
      const FieldSpec(
        'skip_tls_verification',
        "Don't check the certificate",
        kind: FieldKind.toggle,
        help:
            'Only for your own storage with a self-signed certificate. Others on the network could then read backups.',
      ),
    ] else ...[
      // Coolify hides the username like a secret, so it can be missing here.
      FieldSpec(
        'key',
        'Username',
        required: isNew || storage.json.containsKey('key'),
        hint: isNew || storage.json.containsKey('key') ? null : 'Leave empty to keep the saved one',
        emptyText: storage != null && !storage.json.containsKey('key')
            ? "Hidden. Your token can't read it."
            : 'Not set',
      ),
      if (sftp) ...[
        const FieldSpec(
          _login,
          'Log in with',
          kind: FieldKind.select,
          required: true,
          options: [Option(_byKey, 'Private key'), Option(_byPassword, 'Password')],
        ),
        FieldSpec(
          'private_key_uuid',
          'Private key',
          kind: FieldKind.select,
          required: true,
          help: keys.isEmpty ? 'Add a private key under More first.' : 'Its public key must be on the SFTP server.',
          options: [for (final k in keys) Option(k.uuid, k.name)],
          visibleWhen: (v) => v[_login] == _byKey,
        ),
      ],
      secret('secret', 'Password', visibleWhen: sftp ? (v) => v[_login] == _byPassword : null),
    ],
  ];
}

/// Values for the read-only rows.
Map<String, Object?> storageValues(BackupStorage s) => {
  ...s.json,
  _login: s.json['private_key_uuid'] == null ? _byPassword : _byKey,
};

/// Asks Coolify to connect, and says how that went.
Future<void> checkStorage(BuildContext context, WidgetRef ref, String uuid) async {
  final repository = ref.read(storageRepositoryProvider);
  await runAction(context, () async {
    final result = await repository.validate(uuid);
    if (!context.mounted) return;
    if (result.valid) {
      toast(context, 'The connection works', tone: Tone.success);
    } else {
      await showAppSheet<void>(
        context,
        builder: (_) => SheetBody(
          title: "Coolify couldn't connect",
          subtitle: 'Backups are not copied here until this works.',
          child: CodeView(result.message),
        ),
      );
    }
  });
  if (!context.mounted) return;
  ref.invalidate(storagesProvider);
  ref.invalidate(storageProvider(uuid));
}
