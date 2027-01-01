import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../core/ssh/ssh.dart';
import '../../../ui/ui.dart';
import '../data/server.dart';
import '../data/servers_repository.dart';
import '../widgets/new_server.dart';
import '../widgets/usage.dart';

class ServersScreen extends ConsumerStatefulWidget {
  const ServersScreen({super.key});
  @override
  ConsumerState<ServersScreen> createState() => _ServersScreenState();
}

class _ServersScreenState extends ConsumerState<ServersScreen> {
  String _query = '';

  bool _matches(Server s) => '${s.name} ${s.description ?? ''} ${s.ip}'.toLowerCase().contains(_query.toLowerCase());

  @override
  Widget build(BuildContext context) {
    final servers = ref.watch(serversProvider);
    return AppPage(
      title: 'Servers',
      actions: [AppIconButton(LucideIcons.plus, label: 'New server', onPressed: () => chooseNewServer(context, ref))],
      onRefresh: () => ref.refresh(serversProvider.future),
      children: [
        if ((servers.value?.length ?? 0) > 5)
          SearchField(hint: 'Search servers', onChanged: (v) => setState(() => _query = v)),
        AsyncView(
          value: servers,
          onRetry: () => ref.invalidate(serversProvider),
          isEmpty: (list) => list.isEmpty,
          empty: EmptyState(
            icon: LucideIcons.server,
            title: 'No servers yet',
            text: 'Add a server to run applications, databases and services.',
            action: AppButton(
              'New server',
              kind: ButtonKind.primary,
              icon: LucideIcons.plus,
              onPressed: () => chooseNewServer(context, ref),
            ),
          ),
          data: (list) {
            final shown = list.where(_matches).toList();
            if (shown.isEmpty) {
              return const EmptyState(
                icon: LucideIcons.searchX,
                title: 'No matching servers',
                text: 'Try a different search.',
              );
            }
            return AppGrid(children: [for (final s in shown) _ServerCard(s)]);
          },
        ),
      ],
    );
  }
}

class _ServerCard extends ConsumerWidget {
  const _ServerCard(this.server);
  final Server server;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ssh = ref.watch(sshReadyProvider(server.uuid)).value ?? false;
    return AppCard(
      onTap: () => context.push(Routes.server(server.uuid)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const RowIcon(LucideIcons.server),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(server.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.t.title),
                    Text(server.ip, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.t.caption),
                  ],
                ),
              ),
            ],
          ),
          if (server.description != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(server.description!, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.t.dim),
            ),
          const SizedBox(height: 8),
          StatusBadge(server.status),
          if (ssh) UsageLine(server.uuid),
        ],
      ),
    );
  }
}
