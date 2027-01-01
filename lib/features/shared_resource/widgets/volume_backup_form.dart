import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../ui/ui.dart';
import '../data/volume_backups.dart';
import 'schedule_field.dart';

const _s3 = 's3:';
const _defaults = <String, Object?>{
  'enabled': true,
  'save_s3': false,
  'disable_local_backup': false,
  'stop_during_backup': false,
  'retention_amount_locally': 7,
  'retention_days_locally': 0,
  'retention_max_storage_locally': 0,
  'retention_amount_s3': 7,
  'retention_days_s3': 0,
  'retention_max_storage_s3': 0,
  'timeout': 3600,
  'missing_backup_notification_days': 0,
};

bool _toS3(Map<String, Object?> v) => v['save_s3'] == true;
String? _positive(Object? v) => v is num && v >= 0 ? null : 'Use 0 or more.';
String? _whole(Object? v) => v is num && v >= 0 && v == v.toInt() ? null : 'Use a whole number, 0 or more.';
String? _timeout(Object? v) => v is num && v >= 60 && v <= 36000 ? null : 'Use 60 to 36000 seconds.';
String? _alert(Object? v) => v is num && v >= 0 && v <= 365 ? null : 'Use 0 to 365 days.';

/// [storages] are the ones to choose from. One that is saved but not usable now stays in the list,
/// because what the form leaves out is removed from the schedule.
List<FieldSpec> backupFields(List<S3Option> storages) => [
  const FieldSpec('enabled', 'On', kind: FieldKind.toggle),
  ...timeFields("the server's timezone"),
  const FieldSpec(
    'stop_during_backup',
    'Stop containers during the backup',
    kind: FieldKind.toggle,
    help: 'Safer for data that is being written to, but the resource is down for a moment.',
  ),
  const FieldSpec('timeout', 'Timeout', kind: FieldKind.number, help: 'In seconds.', validate: _timeout),
  const FieldSpec(
    'missing_backup_notification_days',
    'Missing backup alert after',
    kind: FieldKind.number,
    help: 'Days without a backup. 0 turns it off.',
    validate: _alert,
  ),
  FieldSpec(
    'save_s3',
    'Save to S3 storage',
    kind: FieldKind.toggle,
    help: storages.isEmpty ? 'Add an S3 storage under More first.' : null,
    editable: storages.isNotEmpty,
  ),
  for (final s in storages)
    FieldSpec(
      '$_s3${s.uuid}',
      s.usable ? s.name : '${s.name} (not usable)',
      kind: FieldKind.toggle,
      help: s.usable ? null : 'Fix it under More, Backup storage. Turning it off here stops copying to it.',
      visibleWhen: _toS3,
    ),
  const FieldSpec(
    'disable_local_backup',
    'Delete the local copy after upload',
    kind: FieldKind.toggle,
    visibleWhen: _toS3,
  ),
  for (final (end, place, shownWhen) in const [('locally', 'On the server', null), ('s3', 'In S3 storage', _toS3)]) ...[
    FieldSpec(
      'retention_amount_$end',
      '$place: backups to keep',
      kind: FieldKind.number,
      validate: _whole,
      visibleWhen: shownWhen,
      help: end == 'locally' ? 'The first limit that is reached removes the oldest backup. 0 means no limit.' : null,
    ),
    FieldSpec(
      'retention_days_$end',
      '$place: days to keep',
      kind: FieldKind.number,
      validate: _whole,
      visibleWhen: shownWhen,
    ),
    FieldSpec(
      'retention_max_storage_$end',
      '$place: most space, in GB',
      kind: FieldKind.number,
      validate: _positive,
      visibleWhen: shownWhen,
    ),
  ],
];

Map<String, Object?> backupValues(Json? saved) => {
  ..._defaults,
  for (final key in _defaults.keys)
    if (saved?[key] != null) key: saved![key],
  ...timeValues(saved?.str('frequency')),
  for (final uuid in _savedStorages(saved)) '$_s3$uuid': true,
};

List<Object?> _savedStorages(Json? saved) => switch (saved?['s3_storage_uuids']) {
  final List<Object?> uuids => uuids,
  _ => const [],
};

/// Sets up a schedule, or replaces it. [known] are the settings as far as the app has them.
Future<void> editVolumeBackup(
  BuildContext context,
  WidgetRef ref,
  StorageKey key, {
  required bool exists,
  Json? known,
}) async {
  final repository = ref.read(volumeBackupRepositoryProvider);
  var storages = const <S3Option>[];
  if (!await runAction(context, () async => storages = await ref.read(s3OptionsProvider.future)) || !context.mounted) {
    return;
  }
  final saved = _savedStorages(known);
  storages = [
    for (final s in storages)
      if (s.usable || saved.contains(s.uuid)) s,
  ];
  final ok = await showFormSheet(
    context,
    title: exists ? 'Replace backup schedule' : 'Set up backups',
    subtitle: exists && known == null
        ? "Coolify doesn't send the current settings to apps. What you save here replaces all of them."
        : null,
    changesOnly: false,
    fields: backupFields(storages),
    initial: backupValues(known),
    onSave: (v) {
      final toS3 = v['save_s3'] == true;
      final chosen = [
        for (final e in v.entries)
          if (e.key.startsWith(_s3) && e.value == true) e.key.substring(_s3.length),
      ];
      if (toS3 && chosen.isEmpty) throw const FormatException('Choose at least one S3 storage.');
      final broken = storages.where((s) => !s.usable && chosen.contains(s.uuid)).firstOrNull;
      if (toS3 && broken != null) {
        throw FormatException(
          "Coolify can't use ${broken.name} now, so it won't save this schedule. "
          'Fix it under More, Backup storage, or turn it off here to stop copying to it.',
        );
      }
      return repository.save(key, {
        for (final e in withSchedule(v).entries)
          if (!e.key.startsWith(_s3) && e.value != null) e.key: e.value,
        if (toS3) 's3_storage_uuids': chosen,
      });
    },
  );
  if (!ok || !context.mounted) return;
  ref.invalidate(volumeBackupRunsProvider);
  toast(context, 'Backup schedule saved', tone: Tone.success);
}
