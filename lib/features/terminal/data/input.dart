/// What the keyboard and the clipboard become on their way to the server. Pure functions.
library;

final _arrow = RegExp(r'^\x1b[\[O]([ABCDHF])$');

/// [data] with Ctrl or Alt held, or null for something that those keys don't change, such as the
/// terminal's own answer to a program.
String? withModifiers(String data, {required bool ctrl, required bool alt}) {
  if (!ctrl && !alt) return null;
  final arrow = _arrow.firstMatch(data);
  if (arrow != null) return '\x1b[1;${1 + (alt ? 2 : 0) + (ctrl ? 4 : 0)}${arrow[1]}';
  if (data.length != 1) return null;
  return '${alt ? '\x1b' : ''}${ctrl ? _control(data) : data}';
}

String _control(String key) {
  final code = key.toUpperCase().codeUnitAt(0);
  if (code >= 0x40 && code <= 0x5f) return String.fromCharCode(code - 0x40);
  return switch (key) {
    ' ' => '\x00',
    '/' || '-' => '\x1f',
    '?' => '\x7f',
    _ => key,
  };
}

/// Clipboard text that is safe to hand over: Enter is the only control key left besides Tab. Without this,
/// copied text could hide keystrokes, or pretend that the paste has ended and go on typing.
String cleanPaste(String text) =>
    text.replaceAll(RegExp(r'\r\n|\n'), '\r').replaceAll(RegExp(r'[\x00-\x08\x0a-\x0c\x0e-\x1f\x7f-\x9f]'), '');

int lineCount(String text) => cleanPaste(text).replaceFirst(RegExp(r'\r+$'), '').split('\r').length;

/// More than one line, or a line that would run by itself.
bool runsOnPaste(String text) => cleanPaste(text).contains('\r');
