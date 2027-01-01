import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:xterm/xterm.dart';

import '../../../core/ssh/ssh.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../ui/ui.dart';
import '../data/input.dart';
import '../data/terminal_session.dart';
import '../data/terminals.dart';
import 'extra_keys.dart';
import 'soft_keyboard.dart';
import 'terminal_colors.dart';

/// Pastes the clipboard, asking first when it would run something.
Future<void> pasteInto(BuildContext context, TerminalSession session, {String? text}) async {
  final found = text ?? (await Clipboard.getData(Clipboard.kTextPlain))?.text;
  if (!context.mounted) return;
  if (found == null || cleanPaste(found).isEmpty) return toast(context, 'There is no text to paste');
  if (runsOnPaste(found)) {
    final n = lineCount(found);
    final shown = cleanPaste(found).replaceAll('\r', '\n').trim();
    final ok = await confirmAction(
      context,
      title: 'Paste ${n == 1 ? 'a line that runs' : '$n lines'}?',
      text:
          'Each line may run as soon as it is pasted.\n\n'
          '${shown.length > 400 ? '${shown.substring(0, 400)}…' : shown}',
      button: 'Paste',
    );
    if (ok == null) return;
  }
  session.paste(found);
}

Future<void> copyFrom(BuildContext context, TerminalSession session) async {
  final text = session.selectedText;
  if (text == null) return;
  session.controller.clearSelection();
  await copyText(context, text);
}

/// The terminal itself, and under it the extra keys or the reason why it ended.
class ShellView extends ConsumerStatefulWidget {
  const ShellView(this.session, {super.key, required this.onSettings});
  final TerminalSession session;
  final VoidCallback onSettings;

  @override
  ConsumerState<ShellView> createState() => _ShellViewState();
}

class _ShellViewState extends ConsumerState<ShellView> {
  final _focus = FocusNode();
  final _keyboard = GlobalKey<SoftKeyboardState>();
  bool _cleared = false;
  TerminalSession get _session => widget.session;

  @override
  void initState() {
    super.initState();
    _session.onRunningPaste = (text) {
      if (mounted) pasteInto(context, _session, text: text);
    };
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_cleared) return;
    _cleared = true;
    // A message left over from the setup would cover the extra keys.
    final messages = ScaffoldMessenger.of(context);
    WidgetsBinding.instance.addPostFrameCallback((_) => messages.clearSnackBars());
  }

  @override
  void dispose() {
    _session.onRunningPaste = null;
    _focus.dispose();
    super.dispose();
  }

  /// A real keyboard's own copy and paste. xterm's would paste without asking.
  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    final k = HardwareKeyboard.instance;
    final held = k.isMetaPressed || (k.isControlPressed && k.isShiftPressed);
    if (e is! KeyDownEvent || !held) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.keyV) {
      pasteInto(context, _session);
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.keyC) {
      copyFrom(context, _session);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// In the full view there is no bar at the top with the button to leave it.
  Widget _withExit(Widget terminal) => Stack(
    fit: StackFit.expand,
    children: [
      terminal,
      ValueListenableBuilder(
        valueListenable: fullView,
        builder: (context, full, _) => full
            ? Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: context.c.raised.withValues(alpha: 0.85),
                      borderRadius: context.look.round(Gap.radiusCard),
                    ),
                    child: const FullViewButton(),
                  ),
                ),
              )
            : const SizedBox.shrink(),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final size = ref.watch(terminalTextSizeProvider);
    return ListenableBuilder(
      listenable: _session,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            // The row below already keeps clear of the phone's edge.
            child: MediaQuery.removePadding(
              context: context,
              removeBottom: true,
              removeTop: true,
              child: Semantics(
                label: 'Terminal, ${_session.title}',
                child: SoftKeyboard(
                  key: _keyboard,
                  terminal: _session.terminal,
                  focusNode: _focus,
                  enabled: _session.phase == ShellPhase.open,
                  child: PinchZoom(
                    size: size,
                    onSize: ref.read(terminalTextSizeProvider.notifier).set,
                    child: _withExit(
                      TerminalView(
                        _session.terminal,
                        controller: _session.controller,
                        focusNode: _focus,
                        autofocus: true,
                        theme: terminalTheme(context.c, ref.watch(themeProvider.select((t) => t.terminal))),
                        textStyle: TerminalStyle(fontFamily: context.t.mono, fontSize: size),
                        // It has its own text size, which decides how many columns fit.
                        textScaler: TextScaler.noScaling,
                        padding: const EdgeInsets.all(6),
                        // xterm's own handling of the phone's keyboard repeats letters that are typed quickly.
                        hardwareKeyboardOnly: true,
                        onTapUp: (_, _) => _keyboard.currentState?.show(),
                        readOnly: _session.phase != ShellPhase.open,
                        shortcuts: const {},
                        onKeyEvent: _onKey,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: switch (_session.phase) {
              ShellPhase.connecting => const _Connecting(),
              ShellPhase.open => ExtraKeys(_session),
              ShellPhase.ended => _Ended(_session, widget.onSettings),
            },
          ),
        ],
      ),
    );
  }
}

class _Connecting extends StatelessWidget {
  const _Connecting();
  @override
  Widget build(BuildContext context) => Container(
    color: context.c.card,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    child: StatusBadge(const ResourceStatus('Connecting', Tone.warning, changing: true)),
  );
}

class _Ended extends ConsumerWidget {
  const _Ended(this.session, this.onSettings);
  final TerminalSession session;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final kind = session.problem?.kind;
    final settings =
        kind == SshErrorKind.hostKeyChanged || kind == SshErrorKind.notSetUp || kind == SshErrorKind.refused;
    return Container(
      color: context.c.card,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.4),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(session.problem?.message ?? 'The session has ended.', style: context.t.dim),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                if (kind != SshErrorKind.hostKeyChanged)
                  AppButton(
                    'Reconnect',
                    icon: LucideIcons.refreshCw,
                    kind: ButtonKind.primary,
                    onPressed: () => ref.read(terminalsProvider.notifier).reconnect(session),
                  ),
                if (settings) AppButton('SSH settings', icon: LucideIcons.keyRound, onPressed: onSettings),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
