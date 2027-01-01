import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/app_lock.dart';
import '../../../ui/ui.dart';
import '../data/storages.dart';
import '../data/volume_backups.dart';
import '../resource_ref.dart';
import '../sections/volume_backups_section.dart';
import '../widgets/common.dart';
import '../widgets/storage_form.dart';

/// One volume, file or directory: its details, content and backups.
class StorageScreen extends ConsumerWidget {
  const StorageScreen(this.resource, this.uuid, {super.key});
  final ResourceRef resource;
  final String uuid;

  Future<void> _delete(BuildContext context, WidgetRef ref, Storage s) async {
    final repository = ref.read(storageRepositoryProvider);
    final ok = await confirmDelete(
      context,
      ref,
      title: 'Delete this ${s.kind.label.toLowerCase()}?',
      text: switch (s.kind) {
        StorageKind.volume => 'It is removed from this resource. Redeploy for it to take effect.',
        StorageKind.hostFile => 'Only the link is removed. The file stays on the server.',
        _ => 'Coolify also deletes it on the server when it is inside the folder of this resource.',
      },
      name: s.name,
    );
    if (ok == null || !context.mounted) return;
    final done = await runAction(context, () => repository.delete(resource, s), done: 'Deleted');
    if (!done || !context.mounted) return;
    ref.invalidate(storagesProvider(resource));
    context.pop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = storagesProvider(resource);
    final value = ref.watch(provider);
    final storage = value.value?.where((s) => s.uuid == uuid).firstOrNull;
    return AppPage(
      title: storage?.name ?? 'Storage',
      subtitle: storage == null ? null : Text(storage.kind.label),
      narrow: true,
      onRefresh: () {
        ref.invalidate(volumeBackupRunsProvider);
        return ref.refresh(provider.future);
      },
      children: [
        AsyncView(
          value: value,
          onRetry: () => ref.invalidate(provider),
          data: (_) => storage == null
              ? const EmptyState(icon: LucideIcons.searchX, title: 'This storage is gone')
              : SectionColumn([
                  _details(context, ref, storage),
                  if (storage.kind == StorageKind.file) _content(context, ref, storage),
                  if (storage.canBackUp) VolumeBackupsSection(StorageKey(resource, uuid), name: storage.name),
                  DangerZone(
                    title: 'Delete ${storage.kind.label.toLowerCase()}',
                    text: storage.canBackUp
                        ? 'A storage with a backup schedule can only be deleted after its schedule.'
                        : 'This cannot be undone.',
                    action: AppButton(
                      'Delete ${storage.kind.label.toLowerCase()}',
                      kind: ButtonKind.danger,
                      onPressed: () => _delete(context, ref, storage),
                    ),
                  ),
                ]),
        ),
      ],
    );
  }

  Future<void> _save(WidgetRef ref, Storage s, Map<String, Object?> changes) async {
    await ref.read(storageRepositoryProvider).update(resource, s, changes);
    ref.invalidate(storagesProvider(resource));
  }

  Widget _details(BuildContext context, WidgetRef ref, Storage s) => EditableSection(
    title: 'Details',
    values: {...storageValues(s), 'source': s.source},
    savedText: 'Saved. Redeploy to use it.',
    onSave: s.readOnly && resource.kind != ResourceKind.application ? null : (v) => _save(ref, s, v),
    footer: s.readOnly
        ? const Note('This comes from the Docker Compose file, so its name and path are changed there.')
        : null,
    fields: [
      if (s.persistent) FieldSpec('name', 'Name', required: true, copyable: true, editable: !s.readOnly),
      if (s.source != null) const FieldSpec('source', 'Source path', copyable: true, editable: false),
      FieldSpec(
        'mount_path',
        'Destination path',
        required: true,
        copyable: true,
        editable: !s.readOnly,
        help: 'Where it is inside the container.',
        validate: checkMountPath,
      ),
      if (resource.kind == ResourceKind.application)
        const FieldSpec(
          'is_preview_suffix_enabled',
          'Own copy for previews',
          kind: FieldKind.toggle,
          help: 'Preview deployments get their own path that ends in -pr-N, so they never touch production data.',
        ),
    ],
  );

  Widget _content(BuildContext context, WidgetRef ref, Storage s) {
    final why = s.contentHidden
        ? 'Hidden. Reading file content needs a token with the read:sensitive permission.'
        : s.binary
        ? "This is a binary file, so it can't be shown."
        : s.tooLarge
        ? 'This file is too large to show.'
        : null;
    if (why != null) return AppSection(title: 'Content', padded: false, child: Note(why));
    // An .env or config file can hold passwords, so it is hidden like any other secret.
    return AppSection(
      title: 'Content',
      padded: false,
      actions: [
        if (!s.readOnly) AppButton('Edit', icon: LucideIcons.pencil, onPressed: () => _editContent(context, ref, s)),
      ],
      child: AppRows(children: [DetailRow('Content', s.content, secret: true, code: true, emptyText: 'Empty')]),
    );
  }

  Future<void> _editContent(BuildContext context, WidgetRef ref, Storage s) async {
    if (!await ref.read(appLockProvider.notifier).confirm('Edit ${s.name}') || !context.mounted) return;
    final ok = await showFormSheet(
      context,
      title: 'Edit content',
      fields: const [FieldSpec('content', 'Content', kind: FieldKind.code)],
      initial: {'content': s.content},
      onSave: (v) => _save(ref, s, v),
    );
    if (ok && context.mounted) toast(context, 'Saved. Coolify writes the file to the server now.', tone: Tone.success);
  }
}
