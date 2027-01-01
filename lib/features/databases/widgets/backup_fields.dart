import '../../../ui/ui.dart';
import '../data/backups.dart';
import '../data/engine.dart';

/// Which databases go in the backup. It differs per kind, as on the website.
List<FieldSpec> contentFields(DbEngine engine) => [
  if (engine.dumpsAll) const FieldSpec('dump_all', 'Back up all databases', kind: FieldKind.toggle),
  FieldSpec(
    'databases_to_backup',
    switch (engine) {
      DbEngine.mongodb => 'Databases to include',
      DbEngine.sqlite => 'Database files',
      _ => 'Databases',
    },
    hint: engine == DbEngine.mongodb ? 'database:collection1|database2' : 'first,second',
    emptyText: engine == DbEngine.mongodb || engine == DbEngine.sqlite ? 'All' : 'The default database',
    help: switch (engine) {
      DbEngine.mongodb =>
        'Use database:collection1,collection2|database2 to leave out collections. Empty means everything.',
      DbEngine.sqlite => 'File names with commas between them. Empty means every file.',
      _ => 'Names with commas between them. Empty means the default database.',
    },
    visibleWhen: (v) => v['dump_all'] != true,
  ),
];

String? _timeout(Object? v) => v is num && v >= 60 && v <= 36000 ? null : 'Use 60 to 36000 seconds.';
String? _alert(Object? v) => v is num && v >= 0 && v <= 365 ? null : 'Use 0 to 365 days.';
String _alertText(Object? v) => v == null || v == 0 ? 'Off' : 'After $v days';

const runFields = [
  FieldSpec(
    'timeout',
    'Timeout',
    kind: FieldKind.number,
    validate: _timeout,
    display: _secondsText,
    help: 'The longest a whole backup may take, in seconds.',
  ),
  FieldSpec(
    'missing_backup_notification_days',
    'Missing backup alert',
    kind: FieldKind.number,
    validate: _alert,
    display: _alertText,
    help: 'Days without a backup before you get a message. 0 turns it off.',
  ),
];

String _secondsText(Object? v) => v == null ? 'Not set' : '$v seconds';
String? _count(Object? v) => v is num && v >= 0 ? null : 'Use 0 or more.';
String? _whole(Object? v) => v is num && v >= 0 && v == v.toInt() ? null : 'Use a whole number, 0 or more.';
String _amount(Object? v) => _isZero(v) ? 'No limit' : '$v';
String _daysText(Object? v) => _isZero(v) ? 'No limit' : '$v days';
String _gigabytes(Object? v) => _isZero(v) ? 'No limit' : '$v GB';
bool _isZero(Object? v) => v == null || num.tryParse('$v') == 0;

List<FieldSpec> retentionFields(BackupSchedule s) => [
  for (final (end, place) in [('locally', 'On the server'), if (s.toStorage) ('s3', 'In storage')]) ...[
    FieldSpec(
      'database_backup_retention_amount_$end',
      '$place: backups to keep',
      kind: FieldKind.number,
      validate: _whole,
      display: _amount,
    ),
    FieldSpec(
      'database_backup_retention_days_$end',
      '$place: days to keep',
      kind: FieldKind.number,
      validate: _whole,
      display: _daysText,
    ),
    FieldSpec(
      'database_backup_retention_max_storage_$end',
      '$place: most space, in GB',
      kind: FieldKind.number,
      validate: _count,
      display: _gigabytes,
    ),
  ],
];
