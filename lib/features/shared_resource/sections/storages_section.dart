import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../ui/ui.dart';
import '../data/storages.dart';
import '../paths.dart';
import '../resource_ref.dart';
import '../widgets/common.dart';
import '../widgets/storage_form.dart';

/// Volumes, files and directories. Each opens its own page, with its backups.
class StoragesSection extends ConsumerWidget {
  const StoragesSection(this.resource, {super.key});
  final ResourceRef resource;

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    var parts = const <String, String>{};
    if (resource.kind == ResourceKind.service) {
      final ok = await runAction(
        context,
        () async => parts = await ref.read(servicePartNamesProvider(resource.uuid).future),
      );
      if (!ok || !context.mounted) return;
    }
    await showActions(
      context,
      title: 'Add storage',
      actions: [
        for (final (kind, icon, help) in const [
          (StorageKind.volume, LucideIcons.hardDrive, 'Kept by Docker between deployments.'),
          (StorageKind.file, LucideIcons.fileText, 'A file with content you write here.'),
          (StorageKind.hostFile, LucideIcons.fileSymlink, 'A file that is already on the server.'),
          (StorageKind.directory, LucideIcons.folder, 'A directory on the server.'),
        ])
          SheetAction(kind.label, icon, () => addStorage(context, ref, resource, kind, parts: parts), help: help),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final parts = resource.kind == ResourceKind.service
        ? ref.watch(servicePartNamesProvider(resource.uuid)).value ?? const {}
        : const <String, String>{};
    return AsyncView(
      value: ref.watch(storagesProvider(resource)),
      onRetry: () => ref.invalidate(storagesProvider(resource)),
      isEmpty: (s) => s.isEmpty,
      empty: EmptyState(
        icon: LucideIcons.hardDrive,
        title: 'No persistent storage',
        text: 'Add a volume, file or directory to keep data between deployments.',
        action: AppButton('Add storage', icon: LucideIcons.plus, onPressed: () => _add(context, ref)),
      ),
      data: (all) => SectionColumn([
        Align(
          alignment: Alignment.centerRight,
          child: AppButton('Add storage', icon: LucideIcons.plus, onPressed: () => _add(context, ref)),
        ),
        for (final kind in StorageKind.values)
          if (all.any((s) => s.kind == kind))
            AppSection(
              title: kind.plural,
              padded: false,
              child: AppRows(
                children: [
                  for (final s in all)
                    if (s.kind == kind)
                      AppRow(
                        title: s.name,
                        subtitle: Text(
                          [
                            if (s.persistent) s.mountPath else ?s.source,
                            ?parts[s.partUuid],
                            if (s.readOnly) 'Read-only',
                          ].join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => context.push(storagePath(resource, s.uuid)),
                      ),
                ],
              ),
            ),
      ]),
    );
  }
}
