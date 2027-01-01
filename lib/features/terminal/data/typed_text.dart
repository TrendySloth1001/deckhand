/// Turns what the on-screen keyboard reports into keystrokes, each exactly once.
///
/// A phone keyboard edits a hidden text box and reports the whole text each time. Clearing the box after
/// every letter, as terminals often do, goes wrong with fast typing: letters that were on their way when it
/// was cleared are reported again. So the box is left alone while typing, and only the difference between two
/// reports counts.
class TypedText {
  /// Filler in front of the text, so that Backspace always has something to delete. There are two kinds: after
  /// a reset, a late report can be recognised by the filler it still carries.
  static const _length = 16, _fillers = [' ', '\u00a0'];
  int _kind = 0;
  late final List<String> _last = [for (final f in _fillers) f * _length];

  /// What the box should hold after a reset.
  String get text => _last[_kind];

  bool get used => text.length != _length || text != _fillers[_kind] * _length;

  /// Too little filler is left for more Backspaces.
  bool get worn => _filler(text, _kind) < _length ~/ 2;

  void reset() {
    _kind = 1 - _kind;
    _last[_kind] = _fillers[_kind] * _length;
  }

  /// How many characters to delete, and what was then typed.
  ({int deletes, String inserts}) update(String now) {
    final kind = now.isEmpty ? _kind : _fillers.indexOf(now[0]);
    final k = kind < 0 ? _kind : kind;
    final before = _last[k];
    _last[k] = now;
    var same = 0;
    while (same < before.length && same < now.length && before.codeUnitAt(same) == now.codeUnitAt(same)) {
      same++;
    }
    // Not in the middle of an emoji.
    if (same > 0 && _isHigh(before.codeUnitAt(same - 1))) same--;
    final filler = _filler(before, k);
    final typed = same < filler ? before.substring(filler) : before.substring(same);
    // Deleting a whole word can take the filler along. That is still one press, so it counts once.
    final deletes = typed.isNotEmpty ? typed.runes.length : (same < filler ? 1 : 0);
    return (deletes: deletes, inserts: now.substring(same));
  }

  static int _filler(String s, int kind) {
    var n = 0;
    while (n < s.length && n < _length && s[n] == _fillers[kind]) {
      n++;
    }
    return n;
  }

  static bool _isHigh(int unit) => unit >= 0xd800 && unit <= 0xdbff;
}
