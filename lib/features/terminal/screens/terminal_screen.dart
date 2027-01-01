import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../core/ssh/ssh_setup.dart';
import '../../../ui/ui.dart';
import '../data/servers.dart';
import '../data/terminal_session.dart';
import '../data/terminals.dart';
import '../paths.dart';
import '../widgets/session_actions.dart';

/// Every open terminal, and the way to a new one.
class TerminalScreen extends ConsumerWidget {
  const TerminalScreen({super.key});

  /// Which server, unless there is only one. What to open on it is the next question.
  Future<void> _new(BuildContext context, WidgetRef ref, List<TerminalServer> servers) async {
    final setups = {for (final s in servers) s.uuid: await ref.read(sshSetupProvider(s.uuid).future)};
    if (!context.mounted) return;
    var uuid = servers.first.uuid;
    if (servers.length > 1) {
      final picked = await pickOption<String>(
        context,
        title: 'New session on',
        options: [
          for (final s in servers) Option(s.uuid, s.name, help: _note(s, setups[s.uuid]), icon: LucideIcons.server),
        ],
      );
      if (picked == null || !context.mounted) return;
      uuid = picked.value;
    }
    context.push(setups[uuid]?.ready ?? false ? TerminalPaths.targets(uuid) : TerminalPaths.setup(uuid));
  }

  static String _note(TerminalServer server, SshSetup? setup) => !server.terminalOn
      ? 'Terminals are turned off in Coolify'
      : !server.reachable
      ? "Coolify can't reach it"
      : setup?.ready ?? false
      ? '${setup!.target.user}@${setup.target.host}'
      : 'SSH is not set up on this phone';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessions = ref.watch(terminalsProvider), servers = ref.watch(terminalServersProvider);
    final some = servers.value ?? const <TerminalServer>[];
    return AppPage(
      title: 'Terminal',
      subtitle: sessions.isEmpty ? null : Text(count(sessions.length, 'session')),
      narrow: true,
      actions: [
        if (sessions.length > 1)
          AppIconButton(LucideIcons.listX, label: 'Close all', onPressed: () => closeAllSessions(context, ref)),
      ],
      onRefresh: () => ref.refresh(terminalServersProvider.future),
      bottomBar: some.isEmpty
          ? null
          : ActionBar(
              buttons: [
                AppButton(
                  'New session',
                  icon: LucideIcons.plus,
                  kind: ButtonKind.primary,
                  onPressed: () => _new(context, ref, some),
                ),
              ],
            ),
      children: [
        if (sessions.isNotEmpty) ...[
          for (final s in sessions) _SessionCard(s, key: ValueKey(s.id)),
          Text('Sessions go on while you use the rest of the app. They close when it locks.', style: context.t.caption),
        ] else
          AsyncView(
            value: servers,
            onRetry: () => ref.invalidate(terminalServersProvider),
            isEmpty: (list) => list.isEmpty,
            empty: const EmptyState(
              icon: LucideIcons.terminal,
              title: 'No servers yet',
              text: 'Add a server first. Then you can open a terminal on it here.',
            ),
            data: (_) => const EmptyState(
              icon: LucideIcons.squareTerminal,
              title: 'No open sessions',
              text: 'Start one on a server or inside a container. It goes on while you use the rest of the app.',
            ),
          ),
      ],
    );
  }
}

/// A terminal with its state and what it printed last.
class _SessionCard extends ConsumerWidget {
  const _SessionCard(this.session, {super.key});
  final TerminalSession session;

  void _open(BuildContext context) =>
      context.push(TerminalPaths.session(session.serverUuid, container: session.container, session: session.id));

  void _more(BuildContext context, WidgetRef ref) => showActions(
    context,
    title: session.title,
    actions: [
      SheetAction('Open', LucideIcons.squareTerminal, () => _open(context)),
      SheetAction('Rename', LucideIcons.pencil, () => renameSession(context, session)),
      SheetAction(
        'New session here',
        LucideIcons.plus,
        () => context.push(TerminalPaths.another(session.serverUuid, container: session.container)),
      ),
      SheetAction('Reconnect', LucideIcons.refreshCw, () => ref.read(terminalsProvider.notifier).reconnect(session)),
      SheetAction('Close session', LucideIcons.x, () => closeSession(context, ref, session), danger: true),
    ],
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListenableBuilder(
    listenable: Listenable.merge([session, session.printed]),
    builder: (context, _) {
      final c = context.c, last = session.lastLine;
      return AppSection(
        padded: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppRow(
              leading: RowIcon(session.container == null ? LucideIcons.server : LucideIcons.box),
              title: session.title,
              subtitle: Text.rich(
                TextSpan(
                  children: [
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: _Dot(switch (session.phase) {
                          ShellPhase.open => c.success,
                          ShellPhase.connecting => c.warning,
                          ShellPhase.ended => c.fgFaint,
                        }),
                      ),
                    ),
                    TextSpan(text: '${phaseLabel(session.phase)} · ${session.place} · ${timeAgo(session.opened)}'),
                  ],
                ),
              ),
              chevron: false,
              trailing: AppIconButton(
                LucideIcons.ellipsis,
                label: 'Options for ${session.title}',
                onPressed: () => _more(context, ref),
              ),
              onTap: () => _open(context),
              onLongPress: () => _more(context, ref),
            ),
            if (last.isNotEmpty)
              ExcludeSemantics(
                child: GestureDetector(
                  onTap: () => _open(context),
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(6, 0, 6, 6),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                    decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(Gap.radiusControl)),
                    child: Text(
                      last,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.t.code.copyWith(fontSize: 12, color: c.fgDim),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _Dot extends StatelessWidget {
  const _Dot(this.color);
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 7,
    height: 7,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

String phaseLabel(ShellPhase p) => switch (p) {
  ShellPhase.connecting => 'Connecting',
  ShellPhase.open => 'Connected',
  ShellPhase.ended => 'Ended',
};
