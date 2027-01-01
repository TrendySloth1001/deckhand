import 'package:deckhand/features/terminal/data/typed_text.dart';
import 'package:flutter_test/flutter_test.dart';

/// Plays keys into a pretend phone keyboard and returns what the server would end up with.
String play(TypedText t, List<String> reports, {String line = ''}) {
  for (final r in reports) {
    final c = t.update(r);
    line = String.fromCharCodes(line.runes.take(line.runes.length - c.deletes)) + c.inserts;
  }
  return line;
}

void main() {
  test('fast typing sends every letter once', () {
    final t = TypedText();
    final s = t.text;
    expect(play(t, ['${s}l', '${s}ls', '${s}ls ', '${s}ls -', '${s}ls -la']), 'ls -la');
  });

  test('letters already on their way when the box is reset are not repeated or lost', () {
    final t = TypedText();
    final old = t.text;
    var line = play(t, ['${old}l', '${old}ls']);
    t.reset();
    final fresh = t.text;
    expect(fresh, isNot(old));
    // Sent before the phone saw the reset, then after it.
    line = play(t, ['${old}lss', '${fresh}l', '${fresh}ll'], line: line);
    expect(line, 'lssll');
  });

  test('backspace works on typed text, on older text, and on emoji', () {
    final t = TypedText();
    final s = t.text;
    expect(play(t, ['${s}ab', '${s}a', s]), '');
    expect(play(t, [s.substring(1), s.substring(2)], line: 'older'), 'old');
    t.reset();
    expect(play(t, ['${t.text}a😀', '${t.text}a']), 'a');
  });

  test('a corrected word is replaced', () {
    final t = TypedText();
    final s = t.text;
    expect(play(t, ['${s}teh', '${s}the ']), 'the ');
    t.reset();
    expect(play(t, ['${t.text}a😀', '${t.text}a😁']), 'a😁');
  });

  test('deleting a word never eats more than that word', () {
    final t = TypedText();
    final s = t.text;
    expect(play(t, ['${s}rm', ''], line: 'sudo '), 'sudo ');
  });

  test('asks for a reset before the filler runs out', () {
    final t = TypedText();
    for (var i = 0; i < 9; i++) {
      t.update(t.text.substring(1));
    }
    expect(t.worn, isTrue);
  });
}
