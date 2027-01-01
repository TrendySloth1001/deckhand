import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/api/api_client.dart';
import '../../../../core/api/json.dart';
import '../../../../core/auth/app_lock.dart';
import '../../../../core/format/format.dart';
import '../../../../core/router.dart';
import '../../../../ui/ui.dart';
import '../../data/server.dart';
import '../../data/servers_repository.dart';
import '../../widgets/common.dart';
import '../../widgets/transfer.dart';

class ManageTab extends StatelessWidget {
  const ManageTab(this.server, {super.key});
  final Server server;

  @override
  Widget build(BuildContext context) => server.isCoolifyHost
      ? const EmptyState(
          icon: LucideIcons.shield,
          title: 'Coolify runs here',
          text: 'The server that Coolify runs on can be neither transferred nor deleted.',
        )
      : SectionStack([TransferSection(server), _Delete(server)]);
}

class _Delete extends ConsumerWidget {
  const _Delete(this.server);
  final Server server;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    List<Json> resources = const [];
    var away = false;
    final known = await runAction(context, () async {
      away = await _isAway(ref);
      if (!away) resources = await ref.read(serverResourcesProvider(server.uuid).future);
    });
    if (!known || !context.mounted) return;
    if (away) return _deleteArchive(context, ref);
    final cloud = server.cloud;
    final chosen = await confirmAction(
      context,
      title: 'Delete this server?',
      text: resources.isEmpty
          ? 'Removes the server and its settings from Coolify. This cannot be undone.'
          : '${count(resources.length, 'resource')} on this server ${resources.length == 1 ? 'is' : 'are'} deleted with it. This cannot be undone.',
      button: 'Delete',
      danger: true,
      typeToConfirm: server.name,
      options: [
        if (resources.isNotEmpty) ...const [
          ConfirmOption(
            'resources',
            'Delete all resources',
            help: 'Coolify refuses to delete the server without this.',
          ),
          ConfirmOption(
            'data',
            'Also remove their containers, volumes and files from the server',
            help: 'On: all their data is deleted for good. Off: they keep running, no longer managed by Coolify.',
          ),
        ],
        if (cloud != null && cloud.deletable)
          ConfirmOption('provider', 'Also delete it at ${cloud.name}', help: 'Deletes the machine and all its data.'),
        if (resources.isEmpty && server.reachable)
          const ConfirmOption('key', "Remove Coolify's SSH key from the server"),
      ],
    );
    if (chosen == null || !context.mounted) return;
    final fromProvider = chosen.contains('provider');
    await _send(
      context,
      ref,
      withResources: chosen.contains('resources'),
      // Without resources nothing is lost, and copies of applications that live elsewhere are stopped here.
      removeData: resources.isEmpty || chosen.contains('data'),
      fromProvider: fromProvider,
      removeSshKey: chosen.contains('key') && !fromProvider,
    );
  }

  /// A Coolify without transfers has no such page, and then nothing was transferred.
  Future<bool> _isAway(WidgetRef ref) async {
    try {
      return isTransferredAway(await ref.read(serversRepositoryProvider).part((server.uuid, ServerPart.transfer)));
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.notFound) return false;
      rethrow;
    }
  }

  Future<void> _deleteArchive(BuildContext context, WidgetRef ref) async {
    final ok = await confirmAction(
      context,
      title: 'Delete this server?',
      text:
          'Only the records here are deleted, also those of its resources. Nothing on the server changes. '
          'You can no longer undo the transfer, because the copy for that is deleted too.',
      button: 'Delete',
      danger: true,
      typeToConfirm: server.name,
    );
    if (ok != null && context.mounted) await _send(context, ref);
  }

  Future<void> _send(
    BuildContext context,
    WidgetRef ref, {
    bool withResources = false,
    bool removeData = false,
    bool fromProvider = false,
    bool removeSshKey = false,
  }) async {
    if (!await ref.read(appLockProvider.notifier).confirm('Delete ${server.name}') || !context.mounted) return;
    final ok = await runAction(
      context,
      () => ref
          .read(serversRepositoryProvider)
          .delete(
            server.uuid,
            withResources: withResources,
            removeData: removeData,
            fromProvider: fromProvider,
            removeSshKey: removeSshKey,
          ),
      done: 'Server deleted',
    );
    if (!ok || !context.mounted) return;
    ref.invalidate(serversProvider);
    context.go(Routes.servers);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cloud = server.cloud;
    final away = isTransferredAway(ref.watch(serverPartProvider((server.uuid, ServerPart.transfer))).value);
    return DangerZone(
      title: 'Delete server',
      text: away
          ? 'Another Coolify manages this server. Deleting it here removes only the records, and the way to undo the transfer.'
          : cloud != null && !cloud.deletable
          ? 'Removes the server from Coolify. ${cloud.name} keeps the machine until you cancel it there.'
          : 'Removes the server and its settings from Coolify for good.',
      action: AppButton(
        'Delete server',
        kind: ButtonKind.danger,
        icon: LucideIcons.trash2,
        onPressed: () => _delete(context, ref),
      ),
    );
  }
}
