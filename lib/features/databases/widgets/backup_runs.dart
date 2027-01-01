import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/backups.dart';
import '../data/database.dart';
import 'confirm.dart';
import 'restore_flow.dart';

/// The backups a schedule has made, newest first.
class BackupRuns extends StatefulWidget {
  const BackupRuns(this.db, this.schedule, {super.key});
  final Database db;
  final BackupSchedule schedule;
  @override
  State<BackupRuns> createState() => _BackupRunsState();
}

class _BackupRunsState extends State<BackupRuns> {
  static const _step = 20;
  int _shown = _step;

  @override
  Widget build(BuildContext context) {
    final runs = widget.schedule.runs;
    return AppSection(
      title: runs.isEmpty ? 'Backups' : 'Backups (${runs.length})',
      padded: false,
      child: runs.isEmpty
          ? const EmptyState(
              icon: LucideIcons.history,
              title: 'No backups yet',
              text: 'They show up here after the schedule runs.',
            )
          : AppRows(
              children: [
                for (final r in runs.take(_shown)) _RunRow(widget.db, widget.schedule, r),
                if (runs.length > _shown)
                  Padding(
                    padding: const EdgeInsets.all(Gap.xs),
                    child: AppButton(
                      'Show more',
                      kind: ButtonKind.ghost,
                      onPressed: () => setState(() => _shown += _step),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _RunRow extends ConsumerWidget {
  const _RunRow(this.db, this.schedule, this.run);
  final Database db;
  final BackupSchedule schedule;
  final BackupRun run;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppRow(
    title: dateTime(run.startedAt),
    subtitle: Text(
      [
        if (run.size != null) bytes(run.size),
        if (run.took != null) duration(run.took),
        if (run.succeeded) run.places,
      ].join(' · '),
    ),
    trailing: StatusBadge(run.status, small: true),
    onTap: () => _open(context, ref),
  );

  Future<void> _open(BuildContext context, WidgetRef ref) => showAppSheet<void>(
    context,
    builder: (sheet) => SheetBody(
      title: dateTime(run.startedAt),
      padded: false,
      buttons: [
        if (!run.running)
          AppButton(
            'Delete backup',
            icon: LucideIcons.trash2,
            expand: true,
            kind: ButtonKind.danger,
            onPressed: () {
              Navigator.of(sheet).pop();
              _delete(context, ref);
              return null;
            },
          ),
        if (run.succeeded && run.filename != null && !run.localDeleted && db.engine.restores && db.status.running)
          AppButton(
            'Restore',
            expand: true,
            onPressed: () {
              Navigator.of(sheet).pop();
              restoreFromServer(context, ref, db, path: run.filename, all: schedule.dumpsAll);
              return null;
            },
          ),
      ],
      child: AppRows(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: DetailRow('Status', run.status.label, child: StatusBadge(run.status)),
          ),
          for (final row in [
            DetailRow('Database', run.databaseName, emptyText: 'All databases'),
            DetailRow('Size', run.size == null ? null : bytes(run.size), emptyText: 'Unknown'),
            DetailRow('Took', run.took == null ? null : duration(run.took), emptyText: 'Unknown'),
            DetailRow('Copies', run.places),
            if (run.filename != null) DetailRow('File', run.filename, copyable: true),
            if (run.message != null) DetailRow('Message', run.message, code: true),
            if (run.message == null && run.status.label == 'Failed')
              const DetailRow('Message', null, emptyText: 'Not sent. Reading it needs the read:sensitive permission.'),
          ])
            Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: row),
        ],
      ),
    ),
  );

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final chosen = await confirmDelete(
      context,
      ref,
      title: 'Delete this backup?',
      text: run.filename == null || run.localDeleted
          ? 'This entry is removed from the list.'
          : 'The backup from ${dateTime(run.startedAt)} is deleted from the server. This cannot be undone.',
      name: db.name,
      options: [if (run.inStorage) const ConfirmOption('storage', 'Also delete the copies in storage')],
    );
    if (chosen == null || !context.mounted) return;
    await runAction(
      context,
      () => ref
          .read(backupRepositoryProvider)
          .deleteRun(db.uuid, schedule.uuid, run.uuid, fromStorage: chosen.contains('storage')),
      done: 'Backup deleted',
    );
    if (context.mounted) ref.invalidate(backupsProvider(db.uuid));
  }
}
