import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/json.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/storages.dart';
import '../routes.dart';
import '../widgets/confirm.dart';
import '../widgets/storage_form.dart';
import 'storages_screen.dart';

class StorageScreen extends ConsumerWidget {
  const StorageScreen(this.uuid, {super.key});
  final String uuid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(storageProvider(uuid));
    final storage = value.value;
    return AppPage(
      title: storage?.name ?? 'Backup storage',
      subtitle: storage == null ? null : StorageStatus(storage),
      onRefresh: () {
        ref.invalidate(storageUsesProvider(uuid));
        return ref.refresh(storageProvider(uuid).future);
      },
      bottomBar: storage == null
          ? null
          : AppButton(
              'Check connection',
              icon: LucideIcons.circleCheck,
              expand: true,
              onPressed: () => checkStorage(context, ref, uuid),
            ),
      children: [
        AsyncView(
          value: value,
          onRetry: () => ref.invalidate(storageProvider(uuid)),
          data: (s) => SectionGrid([_Details(s), _Uses(s), _Delete(s)]),
        ),
      ],
    );
  }
}

class _Details extends ConsumerWidget {
  const _Details(this.storage);
  final BackupStorage storage;

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final saved = await editStorage(context, ref, storage.type!, storage: storage);
    if (saved == null || !context.mounted) return;
    toast(context, 'Saved. Check the connection to be sure it works.', tone: Tone.success);
    ref.invalidate(storagesProvider);
    ref.invalidate(storageProvider(storage.uuid));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final type = storage.type;
    final values = storageValues(storage);
    return AppSection(
      title: 'Details',
      padded: false,
      actions: [if (type != null) AppButton('Edit', icon: LucideIcons.pencil, onPressed: () => _edit(context, ref))],
      child: AppRows(
        children: [
          DetailRow('Type', storage.typeLabel, help: 'It cannot change. Add a new storage for another type.'),
          if (type != null)
            for (final f in storageFields(type, storage: storage))
              if ((f.visibleWhen?.call(values) ?? true) && f.key != 'private_key_uuid')
                DetailRow.forField(f, values[f.key]),
          if (type == StorageType.sftp)
            DetailRow(
              'Host key',
              storage.json.str('sftp_host_key'),
              copyable: true,
              emptyText: 'Not saved yet. Check the connection to save it.',
              help: 'Coolify refuses the server if this changes. It can only be reset on the website.',
            ),
        ],
      ),
    );
  }
}

class _Uses extends ConsumerWidget {
  const _Uses(this.storage);
  final BackupStorage storage;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppSection(
    title: 'Used by',
    padded: false,
    child: AsyncView(
      value: ref.watch(storageUsesProvider(storage.uuid)),
      loading: const SkeletonList(rows: 2),
      onRetry: () => ref.invalidate(storageUsesProvider(storage.uuid)),
      isEmpty: (list) => list.isEmpty,
      empty: Padding(
        padding: const EdgeInsets.all(Gap.m),
        child: Text('No database backup is copied here.', style: context.t.dim),
      ),
      data: (list) => AppRows(
        children: [
          for (final u in list)
            AppRow(
              title: u.databaseName,
              subtitle: Text(describeSchedule(u.frequency)),
              onTap: () => context.push(DatabaseRoutes.backup(u.databaseUuid, u.scheduleUuid)),
            ),
        ],
      ),
    ),
  );
}

class _Delete extends ConsumerWidget {
  const _Delete(this.storage);
  final BackupStorage storage;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final chosen = await confirmDelete(
      context,
      ref,
      title: 'Delete ${storage.name}?',
      text: 'Backup schedules stop copying here. Files that are already in the storage stay there.',
      name: storage.name,
    );
    if (chosen == null || !context.mounted) return;
    final ok = await runAction(
      context,
      () => ref.read(storageRepositoryProvider).delete(storage.uuid),
      done: 'Storage deleted',
    );
    if (!ok || !context.mounted) return;
    ref.invalidate(storagesProvider);
    if (context.canPop()) context.pop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => DangerZone(
    title: 'Delete storage',
    text: 'Coolify forgets this storage. The files in it stay.',
    action: AppButton(
      'Delete storage',
      icon: LucideIcons.trash2,
      kind: ButtonKind.danger,
      onPressed: () => _delete(context, ref),
    ),
  );
}
