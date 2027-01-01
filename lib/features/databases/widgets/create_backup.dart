import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/backups.dart';
import '../data/database.dart';
import '../data/storages.dart';
import 'backup_fields.dart';

const _storage = 's3_storage_uuid', _serverOnly = '';

Future<void> createBackup(BuildContext context, WidgetRef ref, Database db) async {
  // A backup can also be kept only on the server, so a failure here shouldn't stop it.
  final storages = await ref.read(storagesProvider.future).catchError((_) => const <BackupStorage>[]);
  if (!context.mounted) return;
  final ok = await showFormSheet(
    context,
    title: 'New backup schedule',
    subtitle: 'How long to keep backups can be set afterwards.',
    saveLabel: 'Create',
    changesOnly: false,
    initial: {...timeValues(null), _storage: _serverOnly},
    fields: [
      ...timeFields(db.timezone),
      ...contentFields(db.engine),
      FieldSpec(
        _storage,
        'Copy to',
        kind: FieldKind.select,
        help: 'A copy outside the server survives if the server is lost.',
        options: [
          const Option(_serverOnly, 'Nowhere, only keep it on the server'),
          for (final s in storages) Option(s.uuid, s.usable ? s.name : '${s.name} (not usable)'),
        ],
      ),
      const FieldSpec('backup_now', 'Also back up now', kind: FieldKind.toggle),
    ],
    onSave: (values) {
      final body = withSchedule(values)..removeWhere((k, v) => v == null);
      final storage = body.remove(_storage);
      if (storage != _serverOnly && storage != null) body.addAll({'save_s3': true, _storage: storage});
      return ref.read(backupRepositoryProvider).create(db.uuid, body);
    },
  );
  if (!ok || !context.mounted) return;
  toast(context, 'Schedule created', tone: Tone.success);
  ref.invalidate(backupsProvider(db.uuid));
}
