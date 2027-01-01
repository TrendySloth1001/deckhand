import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/backups.dart';
import '../data/database.dart';
import '../widgets/backup_copies.dart';
import '../widgets/backup_fields.dart';
import '../widgets/backup_runs.dart';
import '../widgets/confirm.dart';
import 'backups_tab.dart';

/// One backup schedule: its settings, its runs, and deleting it.
class BackupScreen extends ConsumerWidget {
  const BackupScreen({super.key, required this.databaseUuid, required this.scheduleUuid});
  final String databaseUuid, scheduleUuid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final database = ref.watch(databaseProvider(databaseUuid));
    final backups = ref.watch(backupsProvider(databaseUuid));
    final db = database.value;
    final schedule = backups.value?.where((s) => s.uuid == scheduleUuid).firstOrNull;

    Future<void> refresh() {
      ref.invalidate(databaseProvider(databaseUuid));
      return ref.refresh(backupsProvider(databaseUuid).future);
    }

    if (db == null || schedule == null) {
      final failed = db == null ? database : backups;
      return AppPage(
        title: 'Backup schedule',
        onRefresh: refresh,
        children: [
          AsyncView(
            value: failed,
            onRetry: () {
              ref.invalidate(databaseProvider(databaseUuid));
              ref.invalidate(backupsProvider(databaseUuid));
            },
            data: (_) => backups.hasValue && db != null
                ? const EmptyState(
                    icon: LucideIcons.searchX,
                    title: 'Not found',
                    text: 'This schedule no longer exists on the server.',
                  )
                : const SkeletonList(),
          ),
        ],
      );
    }
    return AppPage(
      title: schedule.when,
      subtitle: Text(db.name),
      onRefresh: refresh,
      bottomBar: _Actions(db, schedule),
      notices: [
        if (backups.hasError)
          Callout('${errorText(backups.error!)} Showing what was loaded before.', tone: Tone.warning),
        if (!schedule.enabled)
          const Callout('This schedule is off. No backups are made by themselves.', tone: Tone.warning),
      ],
      children: [
        SectionGrid([
          _Schedule(db, schedule),
          SectionStack([BackupCopies(db, schedule), _Retention(db, schedule)]),
        ]),
        BackupRuns(db, schedule),
        _Delete(db, schedule),
      ],
    );
  }
}

class _Actions extends ConsumerWidget {
  const _Actions(this.db, this.schedule);
  final Database db;
  final BackupSchedule schedule;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.watch(backupRepositoryProvider);
    Future<void> run(Future<void> Function() action, String done) async {
      await runAction(context, action, done: done);
      if (context.mounted) ref.invalidate(backupsProvider(db.uuid));
    }

    return ActionBar(
      buttons: [
        AppButton(
          schedule.enabled ? 'Turn off' : 'Turn on',
          expand: true,
          onPressed: () => run(
            () => repository.update(db.uuid, schedule.uuid, {'enabled': !schedule.enabled}),
            schedule.enabled ? 'Schedule is off' : 'Schedule is on',
          ),
        ),
        AppButton(
          'Run now',
          kind: ButtonKind.primary,
          expand: true,
          onPressed: () => run(() => repository.runNow(db.uuid, schedule.uuid), 'Backup started'),
        ),
      ],
    );
  }
}

class _Schedule extends ConsumerWidget {
  const _Schedule(this.db, this.schedule);
  final Database db;
  final BackupSchedule schedule;

  @override
  Widget build(BuildContext context, WidgetRef ref) => EditableSection(
    title: 'Schedule',
    fields: [
      ...timeFields(db.timezone, current: schedule.frequency),
      ...contentFields(db.engine),
      ...runFields,
    ],
    values: {...schedule.json, ...timeValues(schedule.frequency)},
    onSave: (changes) async {
      final body = withSchedule(changes, current: schedule.frequency);
      if (body.isEmpty) return;
      await ref.read(backupRepositoryProvider).update(db.uuid, schedule.uuid, body);
      ref.invalidate(backupsProvider(db.uuid));
    },
  );
}

class _Retention extends ConsumerWidget {
  const _Retention(this.db, this.schedule);
  final Database db;
  final BackupSchedule schedule;

  @override
  Widget build(BuildContext context, WidgetRef ref) => EditableSection(
    title: 'Retention',
    subtitle: 'The first limit reached removes the oldest backup. 0 means no limit.',
    fields: retentionFields(schedule),
    values: schedule.json,
    onSave: (changes) async {
      await ref.read(backupRepositoryProvider).update(db.uuid, schedule.uuid, changes);
      ref.invalidate(backupsProvider(db.uuid));
    },
  );
}

class _Delete extends ConsumerWidget {
  const _Delete(this.db, this.schedule);
  final Database db;
  final BackupSchedule schedule;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final chosen = await confirmDelete(
      context,
      ref,
      title: 'Delete this schedule?',
      text: 'The schedule and all its backups on the server are deleted. This cannot be undone.',
      name: db.name,
      options: const [
        ConfirmOption('storage', 'Also delete the copies in storage', help: 'Otherwise they stay there.'),
      ],
    );
    if (chosen == null || !context.mounted) return;
    final ok = await runAction(
      context,
      () => ref.read(backupRepositoryProvider).delete(db.uuid, schedule.uuid, fromStorage: chosen.contains('storage')),
      done: 'Schedule deleted',
    );
    if (!ok || !context.mounted) return;
    ref.invalidate(backupsProvider(db.uuid));
    if (context.canPop()) context.pop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => DangerZone(
    title: 'Delete schedule',
    text: 'Removes this schedule and the backups it made.',
    action: AppButton(
      'Delete schedule',
      icon: LucideIcons.trash2,
      kind: ButtonKind.danger,
      onPressed: () => _delete(context, ref),
    ),
  );
}
