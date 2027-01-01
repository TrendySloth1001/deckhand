import 'package:deckhand/features/terminal/data/calm_terminal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('output cannot keep the app busy by repeating a character', () {
    final t = CalmTerminal()..resize(80, 24);
    final watch = Stopwatch()..start();
    t.write('a\x1b[2147483');
    t.write('647b');
    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
    expect(t.buffer.getText().replaceAll('\n', '').trimRight(), 'a' * 81);
  });

  test('a normal repeat still works', () {
    final t = CalmTerminal()..resize(80, 24);
    t.write('-\x1b[9b|');
    expect(t.buffer.getText().trimRight(), '${'-' * 10}|');
  });
}
