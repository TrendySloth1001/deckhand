import 'dart:math' as math;

import 'package:xterm/xterm.dart';

/// A terminal that output can't freeze. A program may ask to repeat the last character, and the package does that
/// as often as it is told: a few bytes in a log could keep the whole app busy for minutes.
class CalmTerminal extends Terminal {
  CalmTerminal() : super(maxLines: 5000);

  /// Programs use it to fill up a line, so a line is enough.
  @override
  void repeatPreviousCharacter(int count) => super.repeatPreviousCharacter(math.min(count, viewWidth));
}
