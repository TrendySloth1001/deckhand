import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/json.dart';
import '../../../ui/ui.dart';
import '../data/storages.dart';
import '../routes.dart';
import '../widgets/storage_form.dart';

/// Places outside the servers where backups are copied to.
class StoragesScreen extends ConsumerWidget {
  const StoragesScreen({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final type = await pickOption(
      context,
      title: 'Kind of storage',
      options: const [
        Option(StorageType.s3, 'S3', help: 'AWS, Cloudflare R2, MinIO and others'),
        Option(StorageType.sftp, 'SFTP', help: 'A server you reach over SSH'),
        Option(StorageType.ftps, 'FTPS', help: 'An FTP server with encryption'),
        Option(StorageType.webdav, 'WebDAV', help: 'Nextcloud and others'),
      ],
    );
    if (type == null || !context.mounted) return;
    final uuid = await editStorage(context, ref, type.value);
    if (uuid == null || !context.mounted) return;
    ref.invalidate(storagesProvider);
    await checkStorage(context, ref, uuid);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final add = AppButton('Add', icon: LucideIcons.plus, onPressed: () => _add(context, ref));
    final storages = ref.watch(storagesProvider);
    return AppPage(
      title: 'Backup storage',
      narrow: true,
      actions: [
        if (storages.value?.isNotEmpty ?? false)
          AppIconButton(LucideIcons.plus, label: 'Add storage', onPressed: () => _add(context, ref)),
      ],
      onRefresh: () => ref.refresh(storagesProvider.future),
      children: [
        AsyncView(
          value: storages,
          onRetry: () => ref.invalidate(storagesProvider),
          isEmpty: (list) => list.isEmpty,
          empty: EmptyState(
            icon: LucideIcons.cloud,
            title: 'No backup storage yet',
            text: 'Add an S3, SFTP, FTPS or WebDAV storage to keep copies of backups outside your servers.',
            action: add,
          ),
          data: (list) => AppSection(
            padded: false,
            child: AppRows(
              children: [
                for (final s in list)
                  AppRow(
                    leading: const RowIcon(LucideIcons.cloud),
                    title: s.name,
                    subtitle: Text([s.typeLabel, ?s.json.str('bucket') ?? s.json.str('endpoint')].join(' · ')),
                    trailing: StorageStatus(s),
                    onTap: () => context.push(DatabaseRoutes.storage(s.uuid)),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class StorageStatus extends StatelessWidget {
  const StorageStatus(this.storage, {super.key});
  final BackupStorage storage;
  @override
  Widget build(BuildContext context) => StatusBadge.text(
    storage.usable ? 'Usable' : 'Not usable',
    storage.usable ? Tone.success : Tone.error,
    small: true,
  );
}
