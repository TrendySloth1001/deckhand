import 'envs.dart';

/// Writes variables as .env text. Values this app can't read become comments, and stay as they are.
String toDotenv(Iterable<EnvVar> envs) => [
  for (final e in envs)
    if (e.locked)
      '# ${e.key} is locked and stays as it is'
    else if (e.valueHidden)
      '# ${e.key} is hidden from this token and stays as it is'
    else if (e.managed)
      '# ${e.key} is set by Coolify'
    else
      '${e.key}=${_quote(e.value ?? '')}',
].join('\n');

String _quote(String v) {
  if (RegExp(r'''^[^\s"'#\\]([^"'#\\\n\r]*[^\s"'#\\])?$''').hasMatch(v) || v.isEmpty) return v;
  if (!v.contains("'") && !v.contains('\r')) return "'$v'";
  return '"${v.replaceAll(r'\', r'\\').replaceAll('"', r'\"').replaceAll('\n', r'\n').replaceAll('\r', r'\r')}"';
}

/// Reads .env text: `KEY=value`, `export KEY=value`, comments, and quoted values over several lines.
/// Throws a [FormatException] that says which line is wrong.
Map<String, String> parseDotenv(String text) {
  final out = <String, String>{};
  final src = text.replaceAll('\r\n', '\n');
  var at = 0;
  int lineAt(int i) => '\n'.allMatches(src.substring(0, i)).length + 1;

  while (at < src.length) {
    var end = src.indexOf('\n', at);
    if (end < 0) end = src.length;
    final line = src.substring(at, end);
    if (line.trim().isEmpty || line.trimLeft().startsWith('#')) {
      at = end + 1;
      continue;
    }
    final number = lineAt(at);
    final eq = line.indexOf('=');
    if (eq < 0) throw FormatException('Line $number has no = sign.');
    final key = line.substring(0, eq).trim().replaceFirst(RegExp(r'^export\s+'), '');
    if (checkEnvKey(key) != null) throw FormatException('Line $number: "$key" is not a valid name.');
    if (out.containsKey(key)) throw FormatException('Line $number: $key is there twice.');

    var start = at + eq + 1;
    while (start < end && (src[start] == ' ' || src[start] == '\t')) {
      start++;
    }
    final quote = start < end ? src[start] : '';
    if (quote == '"' || quote == "'") {
      final close = _closing(src, start + 1, quote);
      if (close < 0) throw FormatException('Line $number: the quote is not closed.');
      var after = src.indexOf('\n', close);
      if (after < 0) after = src.length;
      final rest = src.substring(close + 1, after).trim();
      if (rest.isNotEmpty && !rest.startsWith('#')) {
        throw FormatException('Line ${lineAt(close)}: there is text after the closing quote.');
      }
      final inner = src.substring(start + 1, close);
      out[key] = quote == "'" ? inner : _unescape(inner);
      at = after + 1;
    } else {
      out[key] = src.substring(start, end).replaceFirst(RegExp(r'(^|\s+)#.*$'), '').trim();
      at = end + 1;
    }
  }
  return out;
}

int _closing(String src, int from, String quote) {
  for (var i = from; i < src.length; i++) {
    if (quote == '"' && src[i] == r'\') {
      i++;
    } else if (src[i] == quote) {
      return i;
    }
  }
  return -1;
}

String _unescape(String v) => v.replaceAllMapped(
  RegExp(r'\\(.)', dotAll: true),
  (m) => switch (m[1]!) {
    'n' => '\n',
    'r' => '\r',
    't' => '\t',
    '"' || r'\' || r'$' => m[1]!,
    _ => m[0]!,
  },
);

/// What saving the text would do.
class EnvChanges {
  const EnvChanges({required this.add, required this.change, required this.remove});

  factory EnvChanges.between(List<EnvVar> now, Map<String, String> wanted) {
    final byKey = {for (final e in now) e.key: e};
    return EnvChanges(
      add: {
        for (final w in wanted.entries)
          if (!byKey.containsKey(w.key)) w.key: w.value,
      },
      change: {
        for (final w in wanted.entries)
          if (byKey[w.key] case final e? when !e.managed && (e.valueHidden || (e.value ?? '') != w.value))
            w.key: w.value,
      },
      remove: [
        for (final e in now)
          if (!wanted.containsKey(e.key) && !e.valueHidden && !e.locked && !e.generated) e,
      ],
    );
  }

  final Map<String, String> add, change;
  final List<EnvVar> remove;
  bool get isEmpty => add.isEmpty && change.isEmpty && remove.isEmpty;
}
