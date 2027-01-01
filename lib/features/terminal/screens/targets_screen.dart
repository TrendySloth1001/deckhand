import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../core/ssh/ssh_setup.dart';
import '../../../ui/ui.dart';
import '../data/containers.dart';
import '../data/servers.dart';
import '../paths.dart';

/// The server itself, or one of its running containers.
class TargetsScreen extends ConsumerStatefulWidget {
  const TargetsScreen(this.serverUuid, {super.key});
  final String serverUuid;

  @override
  ConsumerState<TargetsScreen> createState() => _TargetsScreenState();
}

class _TargetsScreenState extends ConsumerState<TargetsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final uuid = widget.serverUuid;
    final server = ref.watch(terminalServerProvider(uuid));
    final target = ref.watch(sshSetupProvider(uuid)).value?.target;
    final containers = ref.watch(runningContainersProvider(uuid));
    return AppPage(
      title: server.value?.name ?? 'Terminal',
      subtitle: target == null ? null : Text('${target.user}@${target.host}'),
      narrow: true,
      onRefresh: () => ref.refresh(runningContainersProvider(uuid).future),
      children: [
        AppSection(
          title: 'Server',
          padded: false,
          child: AppRows(
            children: [
              AppRow(
                leading: const RowIcon(LucideIcons.terminal),
                title: 'Open a terminal on the server',
                onTap: () => context.push(Routes.shell(uuid)),
              ),
              AppRow(
                leading: const RowIcon(LucideIcons.keyRound),
                title: 'SSH settings',
                subtitle: const Text('Address, keys and removing access'),
                onTap: () => context.push(TerminalPaths.setup(uuid)),
              ),
            ],
          ),
        ),
        if ((containers.value?.length ?? 0) > 8)
          SearchField(hint: 'Search containers', onChanged: (v) => setState(() => _query = v.toLowerCase())),
        AsyncView(
          value: containers,
          onRetry: () => ref.invalidate(runningContainersProvider(uuid)),
          isEmpty: (list) => list.isEmpty,
          empty: const EmptyState(
            icon: LucideIcons.box,
            title: 'No running containers',
            text: 'Start an application, database or service on this server, then pull to refresh.',
          ),
          data: (list) {
            final shown = [
              for (final c in list)
                if (c.name.toLowerCase().contains(_query)) c,
            ];
            if (shown.isEmpty) {
              return const EmptyState(
                icon: LucideIcons.searchX,
                title: 'No matching containers',
                text: 'Try a different search.',
              );
            }
            return AppSection(
              title: 'Running containers',
              padded: false,
              child: AppRows(children: [for (final c in shown) _row(context, c)]),
            );
          },
        ),
      ],
    );
  }

  Widget _row(BuildContext context, RunningContainer c) => AppRow(
    leading: const RowIcon(LucideIcons.box),
    title: c.name,
    subtitle: Text([?c.status, ?c.image].join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis),
    onTap: () => context.push(Routes.shell(widget.serverUuid, container: c.name)),
  );
}
