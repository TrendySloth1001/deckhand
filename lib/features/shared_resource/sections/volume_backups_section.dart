import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/schedule_time.dart';
import '../data/volume_backups.dart';
import '../widgets/common.dart';
import '../widgets/runs_pager.dart';
import '../widgets/volume_backup_form.dart';

/// The backup schedule of one volume or directory, and its runs.
class VolumeBackupsSection extends ConsumerStatefulWidget {
  const VolumeBackupsSection(this.storage, {super.key, required this.name});
  final StorageKey storage;
  final String name;
  @override
  ConsumerState<VolumeBackupsSection> createState() => _VolumeBackupsSectionState();
}

class _VolumeBackupsSectionState extends ConsumerState<VolumeBackupsSection> {
  int _page = 1;

  StorageKey get _key => widget.storage;

  Future<void> _run() async {
    final repository = ref.read(volumeBackupRepositoryProvider);
    final ok = await runAction(context, () => repository.run(_key), done: 'Backup started');
    if (!ok || !mounted) return;
    setState(() => _page = 1);
    ref.invalidate(volumeBackupRunsProvider);
  }

  Future<void> _delete() async {
    final repository = ref.read(volumeBackupRepositoryProvider);
    final ok = await confirmDelete(
      context,
      ref,
      title: 'Delete backup schedule?',
      text: 'The schedule and every backup it made are deleted, also in S3 storage. This cannot be undone.',
      name: widget.name,
    );
    if (ok == null || !mounted) return;
    await runAction(context, () => repository.delete(_key), done: 'Backup schedule deleted');
    if (mounted) ref.invalidate(volumeBackupRunsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final provider = volumeBackupRunsProvider((_key, _page));
    final known = ref.watch(savedBackupSettingsProvider)[_key];
    return AsyncView(
      value: ref.watch(provider),
      loading: const SkeletonList(rows: 3),
      onRetry: () => ref.invalidate(provider),
      data: (found) => found == null
          ? AppSection(
              title: 'Backups',
              padded: false,
              child: EmptyState(
                icon: LucideIcons.archive,
                title: 'No backups',
                text: 'Set a schedule to archive this storage.',
                action: AppButton('Set up', onPressed: () => editVolumeBackup(context, ref, _key, exists: false)),
              ),
            )
          : SectionColumn([_schedule(known), _runs(found)]),
    );
  }

  Widget _schedule(Map<String, dynamic>? known) => AppSection(
    title: 'Backup schedule',
    padded: false,
    actions: [
      AppButton(
        known == null ? 'Replace' : 'Edit',
        icon: LucideIcons.pencil,
        onPressed: () => editVolumeBackup(context, ref, _key, exists: true, known: known),
      ),
    ],
    child: AppRows(
      children: [
        if (known == null)
          const Note("This storage has a backup schedule. Coolify doesn't send its settings to apps, only its runs.")
        else ...[
          DetailRow('Schedule', describeSchedule(known['frequency']?.toString())),
          DetailRow(
            'Status',
            null,
            child: StatusBadge.text(
              known['enabled'] == false ? 'Off' : 'On',
              known['enabled'] == false ? Tone.neutral : Tone.success,
            ),
          ),
          DetailRow(
            'Copies',
            [
              if (known['disable_local_backup'] != true) 'On the server',
              if (known['save_s3'] == true) 'In S3 storage',
            ].join(', '),
          ),
          DetailRow('Containers', known['stop_during_backup'] == true ? 'Stopped during the backup' : 'Keep running'),
        ],
        ButtonWrap([
          AppButton('Back up now', icon: LucideIcons.play, onPressed: _run),
          AppButton('Delete schedule', kind: ButtonKind.danger, onPressed: _delete),
        ]),
      ],
    ),
  );

  Widget _runs(VolumeBackupRuns found) => AppSection(
    title: 'Backups',
    padded: false,
    child: found.runs.isEmpty
        ? const EmptyState(
            icon: LucideIcons.history,
            title: 'No backups yet',
            text: 'They show up here after the schedule runs.',
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppRows(
                children: [
                  for (final r in found.runs)
                    AppRow(
                      title: dateTime(r.startedAt),
                      subtitle: switch (r.summary) {
                        final s? => Text(s, maxLines: 2, overflow: TextOverflow.ellipsis),
                        null => null,
                      },
                      trailing: StatusBadge(r.status, small: true),
                      onTap: () => _open(r, found.messagesIncluded),
                    ),
                ],
              ),
              RunsPager(
                page: _page,
                pages: (found.total / VolumeBackupRuns.pageSize).ceil(),
                onPage: (p) => setState(() => _page = p),
              ),
            ],
          ),
  );

  Future<void> _open(VolumeBackupRun r, bool messages) => showAppSheet<void>(
    context,
    builder: (_) => SheetBody(
      title: dateTime(r.startedAt),
      padded: false,
      child: AppRows(
        children: [
          DetailRow('Status', null, child: StatusBadge(r.status)),
          DetailRow('Finished', r.finishedAt == null ? null : dateTime(r.finishedAt), emptyText: 'Not yet'),
          DetailRow('Size', r.size == null ? null : bytes(r.size), emptyText: 'Unknown'),
          DetailRow('Copies', r.places),
          if (r.filename != null) DetailRow('File', r.filename, copyable: true),
          if (r.message != null)
            DetailRow('Message', r.message, code: true)
          else if (!messages)
            const DetailRow('Message', null, emptyText: 'Hidden. Reading it needs the read:sensitive permission.'),
        ],
      ),
    ),
  );
}
