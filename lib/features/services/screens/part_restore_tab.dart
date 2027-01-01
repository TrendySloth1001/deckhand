import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/app_lock.dart';
import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/restore.dart';
import '../data/service.dart';
import '../widgets/stack.dart';

/// Puts a backup back into a database of the service.
class PartRestoreTab extends ConsumerWidget {
  const PartRestoreTab(this.part, {super.key});
  final ServicePart part;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final job = ref.watch(restoreProvider(part.key));
    final uploading = job.uploading;
    final Widget body;
    if (part.engine == DatabaseEngine.cache) {
      body = const EmptyState(
        icon: LucideIcons.database,
        title: 'Restore is not supported',
        text: "Coolify can't restore a backup into this kind of database.",
      );
    } else if (!part.status.running) {
      body = const EmptyState(
        icon: LucideIcons.database,
        title: 'Start the database first',
        text: 'It must be running before Coolify can restore a backup.',
      );
    } else if (uploading != null) {
      body = UsageBar(label: 'Uploading. Keep the app open.', percent: uploading * 100, text: percent(uploading * 100));
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Use a file from this phone, a file on the server, or one in a backup storage.', style: context.t.dim),
          const SizedBox(height: Gap.s),
          AppButton('Restore a backup', icon: LucideIcons.databaseBackup, onPressed: () => _choose(context, ref)),
        ],
      );
    }
    return SectionStack(
      children: [
        if (job.error case final error?)
          Callout(errorText(error), title: 'The restore did not start', tone: Tone.error),
        AppSection(title: 'Restore a backup', subtitle: 'This changes the data in the database.', child: body),
        if (job.runId case final id?) _Run(part.key, id),
        const Callout(
          'Volume backups are in the Storage tab of the service. Scheduled dumps of this database can only be set up on the website.',
        ),
      ],
    );
  }

  Future<void> _choose(BuildContext context, WidgetRef ref) async {
    final source = await pickOption<String>(
      context,
      title: 'Where is the backup?',
      options: const [
        Option('upload', 'On this phone', icon: LucideIcons.smartphone),
        Option('server', 'On the server', icon: LucideIcons.server),
        Option('s3', 'In a backup storage', icon: LucideIcons.cloud),
      ],
    );
    if (source == null || !context.mounted) return;
    BackupFile? file;
    var storages = const <Option<Object>>[];
    final ready = await runAction(context, () async {
      if (source.value == 'upload') file = await _pickFile();
      if (source.value == 's3') storages = await ref.read(backupStoragesProvider.future);
    });
    if (!ready || !context.mounted || source.value == 'upload' && file == null) return;
    if (source.value == 's3' && storages.isEmpty) {
      toast(context, 'No backup storage is set up yet. Add one under More.', tone: Tone.warning);
      return;
    }
    Map<String, Object?>? options;
    await showFormSheet(
      context,
      title: 'Restore a backup',
      subtitle: file == null ? null : '${file!.name}, ${bytes(file!.size)}',
      fields: restoreFields(source.value, part.engine, storages),
      saveLabel: 'Continue',
      changesOnly: false,
      onSave: (v) async => options = {'source': source.value, ...v},
    );
    if (options == null || !context.mounted) return;
    final sure = await confirmAction(
      context,
      title: 'Restore into ${part.name}?',
      text: 'The backup is run in the live database. What it replaces is gone for good, so make a backup first.',
      button: 'Restore',
      danger: true,
    );
    if (sure == null || !await ref.read(appLockProvider.notifier).confirm('Restore into ${part.name}')) return;
    await ref.read(restoreProvider(part.key).notifier).start(options!, file: file);
  }

  Future<BackupFile?> _pickFile() async {
    final picked = await FilePicker.pickFile();
    if (picked == null) return null;
    final size = await picked.length();
    if (size == null) throw const FormatException("The size of this file can't be read. Save it on the phone first.");
    return BackupFile(name: picked.name, size: size, read: picked.readAsByteStream);
  }
}

/// Only the choices that Coolify uses for this kind of database.
List<FieldSpec> restoreFields(String source, DatabaseEngine engine, List<Option<Object>> storages) {
  bool all(Map<String, Object?> v) => v['dump_all'] == true;
  bool one(Map<String, Object?> v) => !all(v);
  return [
    if (source == 's3')
      FieldSpec('s3_storage_uuid', 'Storage', kind: FieldKind.select, options: storages, required: true),
    if (source != 'upload')
      FieldSpec(
        'path',
        'File path',
        required: true,
        hint: source == 's3' ? '/backups/database.gz' : '/home/user/backup.sql.gz',
      ),
    FieldSpec(
      'dump_all',
      'Backup contains all databases',
      kind: FieldKind.toggle,
      help: engine != DatabaseEngine.postgres
          ? null
          : 'A full restore runs as a superuser and also replaces the administrator password.',
    ),
    if (engine == DatabaseEngine.postgres || engine == DatabaseEngine.mongo)
      FieldSpec(
        'replace_existing',
        'Replace what already exists',
        kind: FieldKind.toggle,
        help: engine == DatabaseEngine.mongo
            ? 'Drops each collection in the backup before restoring it.'
            : 'Drops matching tables and other objects before restoring them.',
        visibleWhen: engine == DatabaseEngine.mongo ? null : one,
      ),
    if (engine == DatabaseEngine.postgres)
      FieldSpec(
        'keep_owners',
        'Keep owners and privileges',
        kind: FieldKind.toggle,
        help: 'Leave this off for a backup from another server, because its roles usually do not exist here.',
        visibleWhen: one,
      ),
    if (engine == DatabaseEngine.mysql)
      FieldSpec(
        'restore_mysql_users',
        'Restore users and privileges',
        kind: FieldKind.toggle,
        help: 'Replaces all users and passwords, including root. Update the passwords in Coolify afterwards.',
        visibleWhen: all,
      ),
  ];
}

class _Run extends ConsumerWidget {
  const _Run(this.part, this.id);
  final PartKey part;
  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = restoreRunProvider((part, id));
    return AsyncView(
      value: ref.watch(provider),
      onRetry: () => ref.invalidate(provider),
      loading: const SkeletonList(rows: 1),
      data: (run) => AppSection(
        title: 'Last restore',
        subtitle: 'Started ${timeAgo(run.startedAt)}',
        actions: [StatusBadge(run.status, small: true)],
        child: run.output != null
            ? CodeView(run.output!)
            : Text(
                run.json.containsKey('output') && run.json['output'] == null
                    ? 'The output is hidden from this token. It needs the read:sensitive permission.'
                    : 'No output yet.',
                style: context.t.dim,
              ),
      ),
    );
  }
}
