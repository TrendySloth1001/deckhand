import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/prefs.dart';
import '../../../ui/ui.dart';

/// The letter size of every log, kept on this phone.
final logTextSizeProvider = NotifierProvider<LogTextSize, double>(LogTextSize.new);

class LogTextSize extends Notifier<double> {
  static const _key = 'logs.textSize';

  @override
  double build() => ref.watch(prefsProvider).getDouble(_key) ?? LogView.defaultTextSize;

  void change(double by) => set(state + by);

  void set(double size) {
    final s = (size.clamp(LogView.smallest, LogView.largest) * 2).round() / 2;
    if (s == state) return;
    state = s;
    ref.read(prefsProvider).setDouble(_key, s);
  }
}

/// For a menu: letters a step smaller or larger, for who doesn't know about pinching.
List<SheetAction> textSizeActions(LogTextSize size) => [
  SheetAction(
    'Larger text',
    LucideIcons.aArrowUp,
    () => size.change(1.5),
    help: 'Or pinch with two fingers.',
  ),
  SheetAction('Smaller text', LucideIcons.aArrowDown, () => size.change(-1.5)),
];
