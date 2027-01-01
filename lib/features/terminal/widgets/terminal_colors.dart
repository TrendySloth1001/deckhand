import 'package:flutter/material.dart';
import 'package:xterm/xterm.dart';

import '../../../core/theme/terminal_colors.dart';
import '../../../ui/ui.dart';

/// The sixteen colours that programs ask for by number, from the app's own palette. A terminal is dark in
/// both modes, like the logs, so they come from the dark tokens.
TerminalTheme terminalTheme(AppColors c, [TerminalColors set = TerminalColors.app]) {
  if (set.colors case [
    final bg,
    final fg,
    final red,
    final green,
    final yellow,
    final blue,
    final magenta,
    final cyan,
    final grey,
  ]) {
    Color bright(Color x) => Color.lerp(x, fg, 0.35)!;
    return TerminalTheme(
      background: bg,
      foreground: fg,
      cursor: fg,
      selection: fg.withValues(alpha: 0.28),
      black: bg,
      red: red,
      green: green,
      yellow: yellow,
      blue: blue,
      magenta: magenta,
      cyan: cyan,
      white: fg,
      brightBlack: grey,
      brightRed: bright(red),
      brightGreen: bright(green),
      brightYellow: bright(yellow),
      brightBlue: bright(blue),
      brightMagenta: bright(magenta),
      brightCyan: bright(cyan),
      brightWhite: fg,
      searchHitBackground: yellow,
      searchHitBackgroundCurrent: green,
      searchHitForeground: bg,
    );
  }
  final d = AppColors.from(accent: c.accent, brightness: Brightness.dark);
  Color named(String id) => readableOn(accents.firstWhere((a) => a.id == id).color, c.terminalBg);
  Color bright(Color x) => Color.lerp(x, d.fg, 0.35)!;
  final blue = named('blue'), magenta = named('violet'), cyan = named('cyan');
  return TerminalTheme(
    background: c.terminalBg,
    foreground: d.fg,
    cursor: d.accentText,
    selection: d.accentText.withValues(alpha: 0.35),
    black: c.terminalBg,
    red: d.error,
    green: d.success,
    yellow: d.warning,
    blue: blue,
    magenta: magenta,
    cyan: cyan,
    white: d.fgDim,
    brightBlack: d.fgFaint,
    brightRed: bright(d.error),
    brightGreen: bright(d.success),
    brightYellow: bright(d.warning),
    brightBlue: bright(blue),
    brightMagenta: bright(magenta),
    brightCyan: bright(cyan),
    brightWhite: d.fg,
    searchHitBackground: d.warning,
    searchHitBackgroundCurrent: d.success,
    searchHitForeground: c.terminalBg,
  );
}
