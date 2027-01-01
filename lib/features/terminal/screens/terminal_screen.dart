import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/ssh/ssh_setup.dart';
import '../../../ui/ui.dart';
import '../data/servers.dart';
import '../data/terminal_session.dart';
import '../data/terminals.dart';
import '../paths.dart';

/// Where a terminal starts: the open ones, and the servers.
class TerminalScreen extends ConsumerWidget {
  const TerminalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessions = ref.watch(terminalsProvider);
    return AppPage(
      title: 'Terminal',
      narrow: true,
      onRefresh: () => ref.refresh(terminalServersProvider.future),
      children: [
        if (sessions.isNotEmpty)
          AppSection(
            title: 'Open sessions',
            subtitle: 'They close when the app locks.',
            padded: false,
            child: AppRows(children: [for (final s in sessions) _SessionRow(s)]),
          ),
        AsyncView(
          value: ref.watch(terminalServersProvider),
          onRetry: () => ref.invalidate(terminalServersProvider),
          isEmpty: (list) => list.isEmpty,
          empty: const EmptyState(
            icon: LucideIcons.terminal,
            title: 'No servers yet',
            text: 'Add a server first. Then you can open a terminal on it here.',
          ),
          data: (list) => AppSection(
            title: 'Servers',
            subtitle: 'This phone connects to them itself, over SSH.',
            padded: false,
            child: AppRows(children: [for (final s in list) _ServerRow(s)]),
          ),
        ),
      ],
    );
  }
}

class _SessionRow extends ConsumerWidget {
  const _SessionRow(this.session);
  final TerminalSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListenableBuilder(
    listenable: session,
    builder: (context, _) => AppRow(
      leading: const RowIcon(LucideIcons.terminal),
      title: session.title,
      subtitle: Text('${session.place} · ${phaseLabel(session.phase)}'),
      chevron: false,
      trailing: AppIconButton(
        LucideIcons.x,
        label: 'Close ${session.title}',
        onPressed: () => ref.read(terminalsProvider.notifier).close(session),
      ),
      onTap: () =>
          context.push(TerminalPaths.session(session.serverUuid, container: session.container, session: session.id)),
    ),
  );
}

String phaseLabel(ShellPhase p) => switch (p) {
  ShellPhase.connecting => 'Connecting',
  ShellPhase.open => 'Connected',
  ShellPhase.ended => 'Ended',
};

class _ServerRow extends ConsumerWidget {
  const _ServerRow(this.server);
  final TerminalServer server;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final setup = ref.watch(sshSetupProvider(server.uuid)).value;
    final ready = setup?.ready ?? false;
    final note = !server.terminalOn
        ? 'Terminals are turned off in Coolify'
        : !server.reachable
        ? "Coolify can't reach it"
        : ready
        ? '${setup!.target.user}@${setup.target.host}'
        : 'SSH is not set up on this phone';
    return AppRow(
      leading: const RowIcon(LucideIcons.server),
      title: server.name,
      subtitle: Text(note, maxLines: 2, overflow: TextOverflow.ellipsis),
      onTap: () => context.push(ready ? TerminalPaths.targets(server.uuid) : TerminalPaths.setup(server.uuid)),
    );
  }
}
