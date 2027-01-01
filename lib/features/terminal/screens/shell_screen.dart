import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/ssh/ssh_setup.dart';
import '../../../ui/ui.dart';
import '../data/servers.dart';
import '../data/terminal_session.dart';
import '../data/terminals.dart';
import '../paths.dart';
import '../widgets/shell_view.dart';
import 'setup_screen.dart';

/// A full-screen terminal on a server or in a container. Shows how to set SSH up when that hasn't been done.
class ShellScreen extends ConsumerStatefulWidget {
  const ShellScreen({super.key, required this.serverUuid, this.container, this.sessionId});
  final String serverUuid;
  final String? container;

  /// A session to go back to.
  final String? sessionId;

  @override
  ConsumerState<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends ConsumerState<ShellScreen> {
  late String? _id = widget.sessionId;

  /// Set once SSH turned out not to be set up. The terminal then waits for a tap, not for the setup to finish.
  bool _settingUp = false;
  bool _asked = false;
  bool _asking = false;
  Object? _problem;

  Future<void> _open(TerminalServer server) async {
    if (_asking) return;
    _asking = true;
    Object? problem;
    try {
      final s = await ref.read(terminalsProvider.notifier).open(server, widget.container);
      if (s != null) _id = s.id;
    } catch (e) {
      problem = e;
    }
    _asking = false;
    if (mounted) setState(() => _problem = problem);
  }

  /// Goes back to a terminal that is already open here, or opens one.
  void _begin(TerminalServer server) {
    if (_asked) return;
    _asked = true;
    final here = ref
        .read(terminalsProvider)
        .where((s) => s.serverUuid == widget.serverUuid && s.container == widget.container)
        .lastOrNull;
    if (_id != null) return;
    if (here != null) {
      _id = here.id;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _open(server);
    });
  }

  void _settings() => context.push(TerminalPaths.setup(widget.serverUuid));

  @override
  Widget build(BuildContext context) {
    final uuid = widget.serverUuid;
    final setup = ref.watch(sshSetupProvider(uuid)), server = ref.watch(terminalServerProvider(uuid));
    final sessions = ref.watch(terminalsProvider);
    if (setup.hasValue && !(setup.value?.ready ?? false) && !_asked) _settingUp = true;
    if (_settingUp) return SetupScreen(uuid, onOpen: () => setState(() => _settingUp = false));

    final s = setup.hasValue ? server.value : null;
    if (s != null) _begin(s);
    final session = sessions.where((x) => x.id == _id).firstOrNull;
    if (session != null) return _page(context, session, s);
    return AppPage(
      title: widget.container ?? s?.name ?? 'Terminal',
      children: [
        if (s == null)
          AsyncView(
            value: setup.hasError ? setup.whenData((_) => null) : server.whenData((_) => null),
            onRetry: () => ref
              ..invalidate(sshSetupProvider(uuid))
              ..invalidate(terminalServersProvider),
            data: (_) => const SkeletonList(),
          )
        else if (_problem != null)
          EmptyState(
            icon: LucideIcons.circleAlert,
            title: "Couldn't open a terminal",
            text: errorText(_problem!),
            action: AppButton('Try again', onPressed: () => _open(s)),
          )
        else
          EmptyState(
            icon: LucideIcons.terminal,
            title: 'No terminal is open here',
            text: 'Terminals close when the app locks, and opening one asks for your fingerprint, face or PIN.',
            action: AppButton(
              'Open terminal',
              icon: LucideIcons.terminal,
              kind: ButtonKind.primary,
              onPressed: () => _open(s),
            ),
          ),
      ],
    );
  }

  Widget _page(BuildContext context, TerminalSession session, TerminalServer? server) => ListenableBuilder(
    listenable: Listenable.merge([session, session.controller]),
    builder: (context, _) => AppPage(
      title: session.title,
      subtitle: Text(session.place),
      actions: [
        if (session.controller.selection != null)
          AppIconButton(LucideIcons.copy, label: 'Copy', onPressed: () => copyFrom(context, session)),
        if (session.phase == ShellPhase.open)
          AppIconButton(LucideIcons.clipboardPaste, label: 'Paste', onPressed: () => pasteInto(context, session)),
        const FullViewButton(),
        AppIconButton(LucideIcons.ellipsis, label: 'More', onPressed: () => _more(session, server)),
      ],
      body: ShellView(session, key: ValueKey(session.id), onSettings: _settings),
    ),
  );

  void _more(TerminalSession session, TerminalServer? server) {
    final all = ref.read(terminalsProvider);
    final terminals = ref.read(terminalsProvider.notifier);
    showActions(
      context,
      title: session.title,
      actions: [
        if (server != null) SheetAction('New session', LucideIcons.plus, () => _another(server)),
        if (all.length > 1) SheetAction('Switch session', LucideIcons.layers, () => _switch(session, all)),
        SheetAction('Text size', LucideIcons.aLargeSmall, _textSize),
        SheetAction('Reconnect', LucideIcons.refreshCw, () => terminals.reconnect(session)),
        SheetAction('SSH settings', LucideIcons.keyRound, _settings),
        SheetAction('Close session', LucideIcons.x, () => _close(session), danger: true),
      ],
    );
  }

  Future<void> _another(TerminalServer server) async {
    await _open(server);
    final p = _problem;
    if (p == null || !mounted) return;
    toast(context, errorText(p), tone: Tone.error);
    setState(() => _problem = null);
  }

  Future<void> _switch(TerminalSession now, List<TerminalSession> all) async {
    final o = await pickOption<String>(
      context,
      title: 'Switch session',
      selected: now.id,
      options: [
        for (final (i, s) in all.indexed)
          Option(s.id, '${i + 1}. ${s.title}', help: s.place, icon: LucideIcons.terminal),
      ],
    );
    if (o != null && mounted) setState(() => _id = o.value);
  }

  Future<void> _textSize() async {
    final width = MediaQuery.sizeOf(context).width;
    final o = await pickOption<double>(
      context,
      title: 'Text size',
      selected: ref.read(terminalTextSizeProvider),
      options: [
        // Many programs are made for 80 letters on a line.
        for (final n in const [80, 120])
          Option(
            TerminalTextSize.fitting(n, width),
            'Fit $n letters on a line',
            help: 'Best with the phone on its side.',
          ),
        for (final s in TerminalTextSize.sizes) Option(s.toDouble(), '$s'),
      ],
    );
    if (o != null) ref.read(terminalTextSizeProvider.notifier).set(o.value);
  }

  Future<void> _close(TerminalSession session) async {
    if (session.phase == ShellPhase.open) {
      final ok = await confirmAction(
        context,
        title: 'Close this session?',
        text: 'Programs that are still running in it stop.',
        button: 'Close session',
      );
      if (ok == null) return;
    }
    ref.read(terminalsProvider.notifier).close(session);
    if (mounted && context.canPop()) context.pop();
  }
}
