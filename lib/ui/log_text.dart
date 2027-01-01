import 'dart:convert';

enum LogLevel { debug, info, warning, error }

/// A log line made readable: its level, and its text without a second timestamp, colour codes or raw JSON.
class LogText {
  const LogText(this.text, this.level, {this.json});

  factory LogText.parse(String raw) {
    var text = raw.replaceAll(_ansi, '').trimRight();
    text = text.replaceFirst(_stamp, '');
    if (text.startsWith('{') && text.endsWith('}')) {
      try {
        final j = jsonDecode(text);
        if (j is Map<String, dynamic>) return _object(j);
      } on FormatException catch (_) {
        // Just text that looks like it.
      }
    }
    final m = _word.firstMatch(text.length > 120 ? text.substring(0, 120) : text);
    final level = m == null ? null : _levels[m[1]!.toLowerCase()];
    // Said by the colour and the label already.
    if (m != null && level != null && m.start == 0) text = text.substring(m.end).trimLeft();
    return LogText(text.isEmpty ? raw : text, level);
  }

  final String text;
  final LogLevel? level;
  final Map<String, dynamic>? json;

  /// Starts a new entry. Others, such as the lines of a stack trace, belong to the one before.
  bool get starts => !text.startsWith(RegExp(r'[ \t}\])]'));

  static final _ansi = RegExp(r'\x1B\[[0-9;?]*[A-Za-z]');
  static final _stamp = RegExp(
    r'^\[?\d{4}[-/]\d\d[-/]\d\d[T ]\d\d:\d\d:\d\d(?:[.,]\d+)?(?:Z| ?[+-]\d\d:?\d\d| UTC)?\]?[ :|-]*',
  );
  static final _word = RegExp(
    r'(?:^|[\s\[(])(?:\[)?(TRACE|DEBUG|INFO|NOTICE|LOG|WARN|WARNING|ERROR|FATAL|CRITICAL|PANIC|(?<=\[)(?:debug|info|warn|warning|error|fatal)(?=\]))\b[\]:)]*(?=\s|$)',
  );
  static const _levels = {
    'trace': LogLevel.debug,
    'debug': LogLevel.debug,
    'info': LogLevel.info,
    'notice': LogLevel.info,
    'log': LogLevel.info,
    'warn': LogLevel.warning,
    'warning': LogLevel.warning,
    'error': LogLevel.error,
    'fatal': LogLevel.error,
    'critical': LogLevel.error,
    'panic': LogLevel.error,
  };

  /// What the usual loggers write: a level as a word or a number, a message, and for requests the address and status.
  static LogText _object(Map<String, dynamic> j) {
    final l = j['level'] ?? j['severity'];
    final level = l is num
        ? (l >= 50
              ? LogLevel.error
              : l >= 40
              ? LogLevel.warning
              : l >= 30
              ? LogLevel.info
              : LogLevel.debug)
        : _levels['$l'.toLowerCase()];
    Object? inside(String outer, String key) => j[outer] is Map ? (j[outer] as Map)[key] : null;
    final error = j['err'] ?? j['error'];
    final message = j['msg'] ?? j['message'] ?? j['event'];
    final took = j['responseTime'] ?? j['duration_ms'] ?? j['durationMs'];
    final parts = [
      [
        ?(j['method'] ?? inside('req', 'method')),
        ?(j['url'] ?? j['path'] ?? inside('req', 'url')),
        ?(j['statusCode'] ?? inside('res', 'statusCode')),
      ].join(' '),
      if (message != null) '$message',
      if (error != null) '${error is Map ? error['message'] ?? error : error}',
      if (took is num) '${took.round()} ms',
    ].where((p) => p.isNotEmpty);
    const known = {'level', 'severity', 'time', 'timestamp', 'pid', 'hostname', 'v'};
    return LogText(
      parts.isNotEmpty
          ? parts.join(' · ')
          : [
              for (final e in j.entries)
                if (!known.contains(e.key)) '${e.key}: ${e.value}',
            ].join('  '),
      level,
      json: j,
    );
  }
}
