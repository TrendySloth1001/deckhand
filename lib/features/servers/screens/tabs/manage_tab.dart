import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
    final known = await runAction(
      context,
      () async => resources = await ref.read(serverResourcesProvider(server.uuid).future),
    );
    if (!known || !context.mounted) return;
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
        if (resources.isNotEmpty)
          const ConfirmOption(
            'resources',
            'Delete all resources',
            help: 'Coolify refuses to delete the server without this.',
          ),
        const ConfirmOption(
          'containers',
          'Remove containers from the server',
          initial: true,
          help: 'Off leaves everything running, no longer managed by Coolify.',
        ),
        if (cloud != null && cloud.deletable)
          ConfirmOption('provider', 'Also delete it at ${cloud.name}', help: 'Deletes the machine and all its data.'),
        if (resources.isEmpty && server.reachable)
          const ConfirmOption('key', "Remove Coolify's SSH key from the server"),
      ],
    );
    if (chosen == null || !context.mounted) return;
    if (!await ref.read(appLockProvider.notifier).confirm('Delete ${server.name}') || !context.mounted) return;
    final fromProvider = chosen.contains('provider');
    final ok = await runAction(
      context,
      () => ref
          .read(serversRepositoryProvider)
          .delete(
            server.uuid,
            withResources: chosen.contains('resources'),
            removeContainers: chosen.contains('containers'),
            fromProvider: fromProvider,
            removeSshKey: chosen.contains('key') && !fromProvider,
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
    return DangerZone(
      title: 'Delete server',
      text: cloud != null && !cloud.deletable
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
