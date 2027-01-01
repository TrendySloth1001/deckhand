import 'package:file_picker/file_picker.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/auth/app_lock.dart';
import '../../../ui/ui.dart';
import '../data/database.dart';
import '../data/engine.dart';
import '../data/restores.dart';
import '../data/storages.dart';
import 'restore_progress.dart';
import 'upload_sheet.dart';

Future<void> chooseRestore(BuildContext context, WidgetRef ref, Database db) => showActions(
  context,
  title: 'Restore from',
  actions: [
    SheetAction(
      'A file on the server',
      LucideIcons.hardDrive,
      () => restoreFromServer(context, ref, db),
      help: 'Such as a backup Coolify made earlier.',
    ),
    SheetAction(
      'Backup storage',
      LucideIcons.cloud,
      () => _fromStorage(context, ref, db),
      help: 'S3, SFTP, FTPS or WebDAV.',
    ),
    SheetAction('A file on this phone', LucideIcons.upload, () => _fromPhone(context, ref, db), help: 'Up to 10 GB.'),
  ],
);

/// [path] is filled in when restoring a backup from the list.
Future<void> restoreFromServer(BuildContext context, WidgetRef ref, Database db, {String? path, bool all = false}) =>
    _restore(
      context,
      ref,
      db,
      source: {'source': 'server'},
      initial: {'path': path, 'dump_all': all},
      fields: const [FieldSpec('path', 'File path on the server', required: true, hint: '/home/user/backup.sql.gz')],
    );

Future<void> _fromStorage(BuildContext context, WidgetRef ref, Database db) async {
  List<BackupStorage>? storages;
  final loaded = await runAction(context, () async => storages = await ref.read(storagesProvider.future));
  if (!loaded || !context.mounted) return;
  if (storages!.isEmpty) return toast(context, 'Add a backup storage first, under More.', tone: Tone.warning);
  await _restore(
    context,
    ref,
    db,
    source: {'source': 's3'},
    fields: [
      FieldSpec(
        's3_storage_uuid',
        'Storage',
        kind: FieldKind.select,
        required: true,
        options: [for (final s in storages!) Option(s.uuid, s.usable ? s.name : '${s.name} (not usable)')],
      ),
      const FieldSpec('path', 'File path in the storage', required: true, hint: '/backups/database.gz'),
    ],
  );
}

Future<void> _fromPhone(BuildContext context, WidgetRef ref, Database db) async {
  PlatformFile? file;
  final picked = await runAction(context, () async => file = await FilePicker.pickFile());
  if (!picked || file == null || !context.mounted) return;
  final upload = await showUpload(context, db.uuid, file!);
  if (upload == null || !context.mounted) return;
  await _restore(
    context,
    ref,
    db,
    source: {'source': 'upload', 'upload_id': upload},
    subtitle: '${file!.name} is on the server and ready.',
    fields: const [],
  );
}

List<FieldSpec> _options(Database db) => [
  if (db.engine != DbEngine.sqlite)
    const FieldSpec('dump_all', 'The backup holds all databases', kind: FieldKind.toggle),
  if (db.engine == DbEngine.postgresql) ...[
    FieldSpec(
      'replace_existing',
      'Replace what already exists',
      kind: FieldKind.toggle,
      help: 'Without it, the restore can fail on tables that are already there.',
      visibleWhen: _single,
    ),
    FieldSpec(
      'keep_owners',
      'Keep owners and permissions',
      kind: FieldKind.toggle,
      help: 'Leave it off for a backup from another server: its users usually do not exist here.',
      visibleWhen: _single,
    ),
  ],
  if (db.engine == DbEngine.mongodb)
    const FieldSpec(
      'replace_existing',
      'Replace collections that already exist',
      kind: FieldKind.toggle,
      help: 'Without it, documents that are already there are skipped.',
    ),
  if (db.engine == DbEngine.mysql || db.engine == DbEngine.mariadb)
    FieldSpec(
      'restore_mysql_users',
      'Also restore users and passwords',
      kind: FieldKind.toggle,
      help: 'Replaces every user here, also root. Save the new passwords under Settings afterwards.',
      visibleWhen: (v) => v['dump_all'] == true,
    ),
  if (db.engine == DbEngine.sqlite)
    FieldSpec(
      'sqlite_database',
      'Restore into',
      kind: FieldKind.select,
      required: true,
      help: 'The file that the backup replaces.',
      options: [for (final f in _sqliteFiles(db)) Option(f, f)],
    ),
];

bool _single(Map<String, Object?> v) => v['dump_all'] != true;

List<String> _sqliteFiles(Database db) => [
  for (final f in (db.json.str('sqlite_databases') ?? '').split(','))
    if (f.trim().isNotEmpty) f.trim(),
];

Future<void> _restore(
  BuildContext context,
  WidgetRef ref,
  Database db, {
  required Map<String, Object?> source,
  required List<FieldSpec> fields,
  Map<String, Object?> initial = const {},
  String? subtitle,
}) async {
  int? id;
  final ok = await showFormSheet(
    context,
    title: 'Restore into ${db.name}',
    subtitle: subtitle,
    fields: [...fields, ..._options(db)],
    initial: {'sqlite_database': _sqliteFiles(db).firstOrNull, ...initial},
    changesOnly: false,
    saveLabel: 'Restore',
    onSave: (values) async {
      final lock = ref.read(appLockProvider.notifier);
      final superuser = db.engine == DbEngine.postgresql && values['dump_all'] == true;
      final sure = await confirmAction(
        context,
        title: 'Restore this backup?',
        text: [
          'This can overwrite the data in ${db.name} and cannot be undone. Make a backup first if you may need it.',
          if (superuser)
            'A full backup runs with every permission and also replaces passwords. Only use one you trust, and save the new password under Settings.',
        ].join(' '),
        button: 'Restore',
        danger: true,
        typeToConfirm: db.name,
      );
      if (sure == null || !await lock.confirm('Restore into ${db.name}')) {
        throw const FormatException('Nothing was restored.');
      }
      id = await ref.read(restoreRepositoryProvider).start(db.uuid, {...source, ...values});
    },
  );
  if (!ok || id == null || !context.mounted) return;
  ref.read(lastRestoreProvider.notifier).started(db.uuid, id!);
  await showRestoreProgress(context, db.uuid, id!);
}
