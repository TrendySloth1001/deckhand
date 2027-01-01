import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/backups.dart';
import '../data/database.dart';
import '../data/storages.dart';
import 'confirm.dart';

/// Where copies of the backups go. A backup can go to several storages at once.
class BackupCopies extends ConsumerWidget {
  const BackupCopies(this.db, this.schedule, {super.key});
  final Database db;
  final BackupSchedule schedule;

  Future<void> _edit(BuildContext context, List<BackupStorage> storages) async {
    final ok = await showAppSheet<bool>(
      context,
      builder: (_) => _EditCopies(db: db, schedule: schedule, storages: storages),
    );
    if (ok == true && context.mounted) toast(context, 'Saved', tone: Tone.success);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(storagesProvider);
    final storages = value.value;
    final chosen = schedule.toStorage ? schedule.storageUuids : const <String>[];
    String nameOf(String uuid) => storages?.where((s) => s.uuid == uuid).firstOrNull?.name ?? 'Removed storage';
    return AppSection(
      title: 'Copies in storage',
      padded: false,
      actions: [
        if (storages != null && storages.isNotEmpty)
          AppButton('Edit', icon: LucideIcons.pencil, onPressed: () => _edit(context, storages)),
      ],
      child: AsyncView(
        value: value,
        loading: const SkeletonList(rows: 1),
        onRetry: () => ref.invalidate(storagesProvider),
        isEmpty: (list) => list.isEmpty,
        empty: EmptyState(
          icon: LucideIcons.cloud,
          title: 'No backup storage yet',
          text: 'Add one to keep copies outside the server.',
          action: AppButton('Open storages', onPressed: () => context.push(Routes.settings('storages'))),
        ),
        data: (_) => AppRows(
          children: [
            DetailRow('Storages', chosen.map(nameOf).join(', '), emptyText: 'None. Backups are only on the server.'),
            if (schedule.toStorage)
              DetailRow('On the server', schedule.keepsLocal ? 'Kept' : 'Deleted after the copy is made'),
          ],
        ),
      ),
    );
  }
}

class _EditCopies extends ConsumerStatefulWidget {
  const _EditCopies({required this.db, required this.schedule, required this.storages});
  final Database db;
  final BackupSchedule schedule;
  final List<BackupStorage> storages;
  @override
  ConsumerState<_EditCopies> createState() => _EditCopiesState();
}

class _EditCopiesState extends ConsumerState<_EditCopies> {
  /// Storages that were removed from Coolify can't be sent back to it.
  late final _chosen = {
    if (widget.schedule.toStorage)
      for (final u in widget.schedule.storageUuids)
        if (widget.storages.any((s) => s.uuid == u)) u,
  };
  late bool _onlyStorage = !widget.schedule.keepsLocal;
  bool _saving = false;
  Object? _error;

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(backupRepositoryProvider)
          .update(
            widget.db.uuid,
            widget.schedule.uuid,
            _chosen.isEmpty
                ? {'save_s3': false, 'disable_local_backup': false}
                : {'save_s3': true, 's3_storage_uuids': _chosen.toList(), 'disable_local_backup': _onlyStorage},
          );
      if (!mounted) return;
      ref.invalidate(backupsProvider(widget.db.uuid));
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => SheetBody(
    title: 'Copies in storage',
    subtitle: 'Each backup is copied to every storage you turn on.',
    buttons: [
      AppButton('Cancel', expand: true, onPressed: _saving ? null : () => Navigator.of(context).pop()),
      AppButton('Save', expand: true, kind: ButtonKind.primary, busy: _saving, onPressed: _save),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) Callout(problemText(_error!), tone: Tone.error),
        for (final s in widget.storages)
          AppSwitchRow(
            label: s.name,
            help: s.usable ? s.typeLabel : '${s.typeLabel}. The last connection check failed.',
            value: _chosen.contains(s.uuid),
            onChanged: (on) => setState(() => on ? _chosen.add(s.uuid) : _chosen.remove(s.uuid)),
          ),
        if (_chosen.isNotEmpty)
          AppSwitchRow(
            label: 'Delete from the server after copying',
            help: 'Saves space. The storage then has the only copy.',
            value: _onlyStorage,
            onChanged: (on) => setState(() => _onlyStorage = on),
          ),
      ],
    ),
  );
}
