import 'package:flutter/painting.dart';

/// The colours of a terminal. The first follows the app; the others are well-known sets.
enum TerminalColors {
  app('Like the app'),
  dracula('Dracula', [0x282A36, 0xF8F8F2, 0xFF5555, 0x50FA7B, 0xF1FA8C, 0xBD93F9, 0xFF79C6, 0x8BE9FD, 0x6272A4]),
  nord('Nord', [0x2E3440, 0xD8DEE9, 0xBF616A, 0xA3BE8C, 0xEBCB8B, 0x81A1C1, 0xB48EAD, 0x88C0D0, 0x7B88A1]),
  gruvbox('Gruvbox', [0x282828, 0xEBDBB2, 0xFB4934, 0xB8BB26, 0xFABD2F, 0x83A598, 0xD3869B, 0x8EC07C, 0x928374]),
  solarized('Solarized', [0x002B36, 0x93A1A1, 0xDC322F, 0x859900, 0xB58900, 0x268BD2, 0xD33682, 0x2AA198, 0x657B83]),
  matrix('Green screen', [0x050A05, 0x4AF626, 0xFF6B6B, 0x4AF626, 0xC6F626, 0x26C6F6, 0xC69CFF, 0x26F6C6, 0x3B8F2C]),
  paper('Paper', [0xFBF7EF, 0x2B2B2B, 0xB3261E, 0x2F6B2F, 0x7A5200, 0x1F4FA3, 0x8A2A7A, 0x0F6A73, 0x6F6A60]);

  const TerminalColors(this.label, [this._rgb = const []]);
  final String label;
  final List<int> _rgb;

  /// Background, letters, red, green, yellow, blue, magenta, cyan and grey. Empty for the app's own.
  List<Color> get colors => [for (final c in _rgb) Color(0xFF000000 | c)];
}
