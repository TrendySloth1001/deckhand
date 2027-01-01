import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../ui/ui.dart';
import '../data/storages.dart';
import '../resource_ref.dart';

String? checkMountPath(Object? v) => '${v ?? ''}'.startsWith('/') ? null : 'Start with /';

/// Opens the form for a new volume, file or directory. [parts] are the containers of a service to choose from.
Future<void> addStorage(
  BuildContext context,
  WidgetRef ref,
  ResourceRef resource,
  StorageKind kind, {
  Map<String, String> parts = const {},
}) async {
  final repository = ref.read(storageRepositoryProvider);
  const onServer = 'A full path, or a path inside the folder of this resource.';
  final ok = await showFormSheet(
    context,
    title: 'Add a ${kind.label.toLowerCase()}',
    saveLabel: 'Add',
    changesOnly: false,
    initial: {'resource_uuid': parts.keys.firstOrNull},
    fields: [
      if (resource.kind == ResourceKind.service)
        FieldSpec(
          'resource_uuid',
          'Part of the service',
          kind: FieldKind.select,
          required: true,
          options: [for (final p in parts.entries) Option(p.key, p.value)],
        ),
      if (kind == StorageKind.volume)
        const FieldSpec('name', 'Name', required: true, hint: 'uploads', help: 'Coolify puts its own id in front.'),
      if (kind == StorageKind.directory)
        const FieldSpec('fs_path', 'Source directory', required: true, hint: './media', help: onServer),
      if (kind == StorageKind.hostFile)
        const FieldSpec(
          'fs_path',
          'Host file path',
          required: true,
          hint: '/etc/app.conf',
          help: 'An existing file on the server. Coolify never changes or deletes it.',
        ),
      FieldSpec(
        'mount_path',
        'Destination path',
        required: true,
        hint: kind == StorageKind.volume || kind == StorageKind.directory ? '/app/data' : '/app/config.json',
        help: 'Where it is inside the container.',
        validate: checkMountPath,
      ),
      if (kind == StorageKind.file) ...const [
        FieldSpec('fs_path', 'Source path', hint: './config.json', help: 'Optional. $onServer'),
        FieldSpec('content', 'Content', kind: FieldKind.code),
      ],
    ],
    onSave: (v) => repository.create(resource, {
      for (final e in v.entries)
        if (e.value != null) e.key: e.value,
      'type': kind == StorageKind.volume ? 'persistent' : 'file',
      if (kind == StorageKind.directory) 'is_directory': true,
      if (kind == StorageKind.hostFile) 'is_host_file': true,
    }),
  );
  if (!ok || !context.mounted) return;
  ref.invalidate(storagesProvider(resource));
  toast(context, 'Added. Redeploy to use it.', tone: Tone.success);
}

Json storageValues(Storage s) => {
  'name': s.name,
  'mount_path': s.mountPath,
  'is_preview_suffix_enabled': s.previewSuffix,
};
