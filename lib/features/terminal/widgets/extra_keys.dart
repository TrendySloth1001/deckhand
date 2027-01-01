import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xterm/xterm.dart';

import '../../../ui/ui.dart';
import '../data/terminal_session.dart';

/// The keys that a phone's keyboard lacks. Ctrl and Alt stay on for the next key.
class ExtraKeys extends StatelessWidget {
  const ExtraKeys(this.session, {super.key});
  final TerminalSession session;

  @override
  Widget build(BuildContext context) {
    final t = session.terminal;
    Widget key(String label, TerminalKey k, {IconData? icon}) =>
        _Key(label: label, icon: icon, onTap: () => t.keyInput(k));
    Widget text(String s, String name) => _Key(label: name, text: s, onTap: () => t.textInput(s));
    return Container(
      decoration: BoxDecoration(
        color: context.c.card,
        border: Border(top: BorderSide(color: context.c.cardBorder)),
      ),
      // Large text settings would leave room for only two or three keys.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              key('Esc', TerminalKey.escape),
              key('Tab', TerminalKey.tab),
              _Key(label: 'Ctrl', on: session.ctrl, onTap: () => session.toggle(ctrl: true)),
              _Key(label: 'Alt', on: session.alt, onTap: () => session.toggle(alt: true)),
              _Key(label: 'Stop the program', text: '^C', onTap: () => t.textInput('\x03')),
              key('Left', TerminalKey.arrowLeft, icon: LucideIcons.arrowLeft),
              key('Up', TerminalKey.arrowUp, icon: LucideIcons.arrowUp),
              key('Down', TerminalKey.arrowDown, icon: LucideIcons.arrowDown),
              key('Right', TerminalKey.arrowRight, icon: LucideIcons.arrowRight),
              text('|', 'Pipe'),
              text('/', 'Slash'),
              text('-', 'Dash'),
              text('~', 'Tilde'),
              key('Home', TerminalKey.home),
              key('End', TerminalKey.end),
              key('PgUp', TerminalKey.pageUp),
              key('PgDn', TerminalKey.pageDown),
              _Key(
                label: 'Hide the keyboard',
                icon: LucideIcons.keyboardOff,
                onTap: () => SystemChannels.textInput.invokeMethod<void>('TextInput.hide'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({required this.label, this.text, this.icon, this.on, required this.onTap});
  final String label;
  final String? text;
  final IconData? icon;

  /// For a key that stays down.
  final bool? on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c, held = on ?? false;
    return Semantics(
      button: true,
      enabled: true,
      label: label,
      toggled: on,
      excludeSemantics: true,
      onTap: onTap,
      // Not a focusable button: taking the focus would hide the keyboard.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          constraints: const BoxConstraints(minWidth: Gap.touch, minHeight: Gap.touch),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: held ? c.accentTint : null,
            border: Border(bottom: BorderSide(width: 2, color: held ? c.accentText : Colors.transparent)),
          ),
          child: icon != null
              ? Icon(icon, size: 17, color: c.fgDim)
              : Text(text ?? label, style: context.t.code.copyWith(color: held ? c.accentText : c.fgDim)),
        ),
      ),
    );
  }
}
