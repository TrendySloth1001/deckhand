/// Takes likely secrets and personal details out of text before it leaves the phone.
/// It can miss some, so nothing that is known to be secret is given to it in the first place.
// ignore_for_file: prefer_interpolation_to_compose_strings
library;

import '../../../core/api/json.dart';

const hiddenMark = '[hidden]';

const _secretWords =
    r'passw(?:or)?d|passwd|passphrase|pwd|secret|token|api[_-]?key|access[_-]?key|private[_-]?key|encryption[_-]?key|app[_-]?key'
    r'|credential|cookie|session[_-]?id|jwt|signature|otp|cvv|dsn|auth(?!or)'
    // Short words only on their own, or `bypass` and `spinning` would count.
    r'|(?<!by|com|tres|sur|en)pass(?:code)?(?![a-z])|(?<![a-z])(?:pin|salt|pepper)(?![a-z])'
    r'|(?:sign(?:ing)?|master|hmac|webhook|licen[cs]e|service|server|client|deploy|ssh|account|storage|shared)[_-]?key(?![a-z])'
    r'|webhook[_-]?url|connection[_-]?string';
final _secretName = RegExp(_secretWords, caseSensitive: false);

/// A name such as `DB_PASSWORD`, whose value must never be sent.
bool isSecretName(String name) => _secretName.hasMatch(name);

final _escapes = RegExp(
  '\x1B(?:\\[[0-?]*[ -/]*[@-~]|\\][^\x07\x1B]*(?:\x07|\x1B\\\\)?|[@-Z\\\\-_])|[\x00-\x08\x0B-\x1F\x7F]',
);
final _keyStart = RegExp('-----BEGIN [A-Z0-9 ]*PRIVATE KEY');
final _keyEnd = RegExp('-----END [A-Z0-9 ]*PRIVATE KEY');

/// Each one keeps its first group and hides the rest.
final _named = [
  // A whole header.
  RegExp(
    r'(\b(?:proxy-)?authorization\b["'
    "'"
    r']?\s*[:=]\s*|\b(?:set-)?cookie["'
    "'"
    r']?\s*[:=]\s*)(.+)',
    caseSensitive: false,
  ),
  RegExp(r'(\b(?:bearer|basic)\s+)([A-Za-z0-9._~+/=-]{8,})', caseSensitive: false),
  // name:password@ in an address. The password may hold anything but spaces and quotes.
  RegExp('(\\b[a-z][a-z0-9+.-]{1,20}://)([^\\s"\'/:]*:[^\\s"\']*@|[^\\s"\'/]*@)', caseSensitive: false),
  RegExp(
    r'([?&](?:key|sig|code|state|hash|email|phone|[\w-]{0,40}(?:' + _secretWords + r')[\w-]{0,40})=)([^&\s"]+)',
    caseSensitive: false,
  ),
  // --password value
  RegExp(
    r'(\s--?[\w-]{0,40}(?:' +
        _secretWords +
        r')[\w-]{0,40}[\s=]+)("[^"]*"|'
            "'[^']*'"
            r'|[^\s"]+)',
    caseSensitive: false,
  ),
  // NAME=value, name: value and "name": "value", also with escaped quotes.
  RegExp(
    r'((?:' +
        _secretWords +
        r')[\w.-]{0,60}(?:\\?["'
            "'"
            r'])?\s*(?:=>|:|=|%3[ad])\s*)(\\?"(?:[^"\\]|\\[^"])*\\?"|'
            "'[^']*'"
            r'|[^\s,;&}]+)',
    caseSensitive: false,
  ),
  // In a sentence. Only with a digit, so that "password is wrong" can still be read.
  RegExp(
    r'(\b(?:password|passcode|otp|pin|token|secret)\b[^=:\n]{0,40}?\b(?:is|was)\s+["'
    "'"
    r']?)((?=\S*\d)\S{4,})',
    caseSensitive: false,
  ),
  RegExp(r'(\bcode(?: is|:)?\s+)(\d{6,8}\b)', caseSensitive: false),
  // Programs that take a password without a name.
  RegExp(r'(\b(?:mysql|mariadb)[\w-]*\s(?:[^\n]{0,200}?\s)?-p)([^\s]+)'),
  RegExp(r'(\bredis-cli\s(?:[^\n]{0,200}?\s)?-a\s+)([^\s]+)'),
  // Addresses that are themselves the key.
  RegExp(
    r'(\b(?:hooks\.slack\.com/(?:services|workflows)/|discord(?:app)?\.com/api/webhooks/|api\.telegram\.org/bot))([^\s"]+)',
    caseSensitive: false,
  ),
  RegExp(r'(/(?:reset|verify|invite|magic|confirm|activate)[\w-]{0,30}/)([\w.~-]{8,})', caseSensitive: false),
];

final _shapes = [
  RegExp(r'\b\d{4,8}(?= is your\b)'),
  // A Telegram bot.
  RegExp(r'\b\d{8,10}:AA[A-Za-z0-9_-]{30,}'),
  // Keys with a known beginning.
  RegExp(
    r'\b(?:sk|pk|rk|whsec|rzp|ghp|gho|ghu|ghs|ghr|github_pat|glpat|xox[abeoprs]|npm|dop_v1|hf|re|SG|AKIA|ASIA|AIza|ya29)[-_.]?[A-Za-z0-9][A-Za-z0-9_.-]{13,}',
  ),
  RegExp(r'\beyJ[A-Za-z0-9_-]{6,}\.[A-Za-z0-9_-]{4,}(?:\.[A-Za-z0-9_-]*)?'),
  RegExp(r'\b\d{1,9}\|[A-Za-z0-9]{20,}'),
  RegExp(r'\bssh-(?:rsa|ed25519|dss) [A-Za-z0-9+/=]{20,}'),
  RegExp(r"[A-Za-z0-9._%+'-]{1,64}@[A-Za-z0-9-]{1,63}(?:\.[A-Za-z0-9-]{1,63})+"),
  // Long random text. What an image is called by its contents is no secret.
  RegExp(
    r'(?<!sha256:)(?<![A-Za-z0-9+/_-])(?=[A-Za-z0-9+/_-]*\d)(?=[A-Za-z0-9+/_-]*[A-Za-z])[A-Za-z0-9+_-]{32,}={0,2}',
  ),
  // Phone numbers: with a country code, or ten digits as written in India.
  RegExp(r'(?<![\w.+-])\+\d{1,3}[\s-]?\d(?:[\s-]?\d){7,11}(?![\w])'),
  RegExp(r'(?<![\w.-])[6-9]\d{4}[\s-]?\d{5}(?![\w.-])'),
  // Card numbers.
  RegExp(r'(?<![\w.-])[3-6]\d{3}(?:[ -]?\d{4}){2}[ -]?\d{2,4}(?![\w.-])'),
];

final _ip = RegExp(r'(?<![\w.])(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})(?![\w.])');

class Redactor {
  final _known = <String>{};
  List<String> _sorted = const [];

  /// How much was taken out so far.
  int hidden = 0;

  /// Values that are known to be secret, which are hidden wherever they show up.
  void learn(Iterable<String> secrets) {
    for (final s in secrets) {
      for (final line in s.split('\n')) {
        final l = line.trim();
        if (l.length < 6) continue;
        _known.add(l);
        final encoded = Uri.encodeComponent(l);
        if (encoded != l) _known.add(encoded);
      }
    }
    // The longest first, or a part of one could leave the rest of another.
    _sorted = _known.toList()..sort((a, b) => b.length.compareTo(a.length));
  }

  /// Learns from a resource's variables. Ordinary words such as `production` stay readable.
  void learnVariables(Iterable<(String, String?)> variables) => learn([
    for (final (name, value) in variables)
      if (value != null && value.length >= 6)
        if (isSecretName(name) ||
            (value.length >= 12 && value.contains(RegExp(r'\d')) && !value.contains(RegExp(r'[\s/:]'))))
          value
        else
          ?RegExp(r'://[^\s:/@]*:(.+)@').firstMatch(value)?[1],
  ]);

  /// Learns every password in an answer of Coolify, such as a database's.
  void learnFields(Json j) => learn([
    for (final MapEntry(:key, :value) in j.entries)
      if (value is String && isSecretName(key)) value,
  ]);

  /// The same number of lines as it was given, so that line numbers keep their meaning.
  List<String> lines(Iterable<String> raw) {
    final out = <String>[];
    var inKey = false;
    for (final line in raw) {
      final l = line.replaceAll(_escapes, '');
      if (inKey || _keyStart.hasMatch(l)) {
        if (!inKey) hidden++;
        // A key on one line has its end there too.
        inKey = !_keyEnd.hasMatch(l);
        out.add(hiddenMark);
      } else {
        out.add(line1(l));
      }
    }
    return out;
  }

  /// One line. Longer than this is never shown either, so the rest is dropped before looking.
  String line1(String line) {
    var s = line.replaceAll(_escapes, '').replaceAll('\n', ' ');
    if (s.length > 4000) s = s.substring(0, 4000);
    for (final k in _sorted) {
      if (!s.contains(k)) continue;
      hidden++;
      s = s.replaceAll(k, hiddenMark);
    }
    for (final r in _named) {
      s = s.replaceAllMapped(r, (m) {
        final value = m[2]!;
        if (value.startsWith(hiddenMark) || value == '[hidden') return m[0]!;
        hidden++;
        return '${m[1]}$hiddenMark';
      });
    }
    for (final r in _shapes) {
      s = s.replaceAllMapped(r, (_) {
        hidden++;
        return hiddenMark;
      });
    }
    // Visitors' addresses. Those inside the server's own networks say nothing about anyone.
    return s.replaceAllMapped(_ip, (m) {
      final a = int.parse(m[1]!), b = int.parse(m[2]!);
      final own = a == 10 || a == 127 || a == 0 || (a == 172 && b >= 16 && b < 32) || (a == 192 && b == 168);
      if (own || [1, 2, 3, 4].any((i) => int.parse(m[i]!) > 255)) return m[0]!;
      hidden++;
      return '[address]';
    });
  }
}
