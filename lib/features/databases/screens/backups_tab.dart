import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/backups.dart';
import '../data/database.dart';
import '../data/restores.dart';
import '../routes.dart';
import '../widgets/create_backup.dart';
import '../widgets/restore_flow.dart';
import '../widgets/restore_progress.dart';

class BackupsTab extends ConsumerWidget {
  const BackupsTab(this.db, {super.key});
  final Database db;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SectionStack([
    AppSection(
      title: 'Schedules',
      padded: false,
      actions: [AppButton('Add', icon: LucideIcons.plus, onPressed: () => createBackup(context, ref, db))],
      child: AsyncView(
        value: ref.watch(backupsProvider(db.uuid)),
        onRetry: () => ref.invalidate(backupsProvider(db.uuid)),
        isEmpty: (list) => list.isEmpty,
        empty: const EmptyState(
          icon: LucideIcons.calendarClock,
          title: 'No backups yet',
          text: 'Add a schedule and Coolify backs this database up by itself.',
        ),
        data: (list) => AppRows(children: [for (final s in list) _ScheduleRow(db, s)]),
      ),
    ),
    if (db.engine.restores) _Restore(db),
  ]);
}

class SectionStack extends StatelessWidget {
  const SectionStack(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, w) in children.indexed) ...[if (i > 0) const SizedBox(height: Gap.m), w],
    ],
  );
}

class _ScheduleRow extends StatelessWidget {
  const _ScheduleRow(this.db, this.schedule);
  final Database db;
  final BackupSchedule schedule;

  @override
  Widget build(BuildContext context) {
    final last = schedule.runs.firstOrNull;
    return AppRow(
      title: schedule.when,
      subtitle: Text(
        [
          if (schedule.dumpsAll) 'All databases' else ?schedule.databases,
          schedule.toStorage ? 'Copied to storage' : 'Only on the server',
          last == null ? 'Never ran' : 'Last ${timeAgo(last.startedAt)}',
        ].join(' · '),
      ),
      trailing: StatusBadge(
        !schedule.enabled
            ? const ResourceStatus('Off', Tone.neutral)
            : last?.status ?? const ResourceStatus('On', Tone.success),
        small: true,
      ),
      onTap: () => context.push(DatabaseRoutes.backup(db.uuid, schedule.uuid)),
    );
  }
}

class _Restore extends ConsumerWidget {
  const _Restore(this.db);
  final Database db;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final last = ref.watch(lastRestoreProvider)[db.uuid];
    return AppSection(
      title: 'Restore',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            db.status.running
                ? 'Put a backup back into this database. It can replace what is in it now.'
                : 'Start the database first. A backup can only be put back while it runs.',
            style: context.t.dim,
          ),
          const SizedBox(height: Gap.s),
          Wrap(
            spacing: Gap.s,
            children: [
              AppButton(
                'Restore a backup',
                icon: LucideIcons.archiveRestore,
                onPressed: db.status.running ? () => chooseRestore(context, ref, db) : null,
              ),
              if (last != null)
                AppButton('Show last restore', onPressed: () => showRestoreProgress(context, db.uuid, last)),
            ],
          ),
        ],
      ),
    );
  }
}
