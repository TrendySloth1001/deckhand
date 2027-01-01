import 'api.dart';
import 'store.dart';

/// A container writes one line every this many seconds.
const _interval = 2;

/// The logs of a running container. They move on with the clock, so polling shows new
/// lines, and the same second always has the same line.
Row containerLogs(Ctx c, Row resource, {String? image}) {
  final now = DateTime.now().toUtc();
  final until = _time(c, 'until', now) ?? now;
  final since = _time(c, 'since', now);
  final asked = c.q('lines');
  final count = asked == 'all' ? 2000 : (int.tryParse(asked ?? '') ?? 100).clamp(1, 10000);
  final timestamps = const {'1', 'true'}.contains(c.q('show_timestamps'));
  final last = until.millisecondsSinceEpoch ~/ 1000 ~/ _interval;
  final kind = '${image ?? resource['image'] ?? resource['build_pack']}';
  final lines = <String>[];
  for (var index = last - count + 1; index <= last; index++) {
    final at = DateTime.fromMillisecondsSinceEpoch(index * _interval * 1000, isUtc: true);
    if (since != null && at.isBefore(since)) continue;
    final text = _line(kind, index, at);
    lines.add(
      timestamps
          ? '${at.toIso8601String().split('.').first.replaceAll('Z', '')}.${(index * 7919 % 1000000000).toString().padLeft(9, '0')}Z $text'
          : text,
    );
  }
  return {'logs': lines.join('\n')};
}

/// An RFC 3339 time, a Unix time, or a duration before now such as `2h`.
DateTime? _time(Ctx c, String name, DateTime now) {
  final value = c.q(name);
  if (value == null) return null;
  final duration = RegExp(r'^(\d+)([smhd])$').firstMatch(value);
  if (duration != null) {
    final amount = int.parse(duration[1]!);
    return now.subtract(switch (duration[2]) {
      's' => Duration(seconds: amount),
      'm' => Duration(minutes: amount),
      'h' => Duration(hours: amount),
      _ => Duration(days: amount),
    });
  }
  final unix = int.tryParse(value);
  if (unix != null) {
    return DateTime.fromMillisecondsSinceEpoch(unix * 1000, isUtc: true);
  }
  final time = DateTime.tryParse(value);
  if (time == null) {
    throw ApiError.invalid({
      name: ['The $name must be a timestamp or a duration such as 2h.'],
    });
  }
  return time.toUtc();
}

String _line(String kind, int index, DateTime at) {
  final time = at.toIso8601String().split('.').first.replaceAll('Z', '');
  final spaced = time.replaceAll('T', ' ');
  final ms = index * 37 % 180 + 3;
  final ip = '198.51.100.${index * 13 % 200 + 20}';
  if (kind.contains('postgres')) {
    return switch (index % 4) {
      0 => '$spaced.214 UTC [27] LOG:  checkpoint starting: time',
      1 =>
        '$spaced.870 UTC [27] LOG:  checkpoint complete: wrote ${ms * 4} buffers (0.${ms % 9}%); write=$ms.102 s, sync=0.011 s',
      2 => '$spaced.118 UTC [${ms + 900}] LOG:  duration: $ms.442 ms  statement: SELECT count(*) FROM orders',
      _ => '$spaced.402 UTC [${ms + 900}] LOG:  connection received: host=$ip port=${40000 + ms}',
    };
  }
  if (RegExp('redis|keydb|dragonfly').hasMatch(kind)) {
    return index.isEven
        ? '1:M $spaced.101 * ${ms * 3} changes in 60 seconds. Saving...'
        : '1:M $spaced.205 * Background saving terminated with success';
  }
  if (RegExp('mongo|mysql|mariadb|clickhouse').hasMatch(kind)) {
    return '{"t":"$time.120Z","s":"I","c":"NETWORK","msg":"Connection accepted","remote":"$ip:${40000 + ms}","connectionCount":${ms % 20 + 1}}';
  }
  if (RegExp('static|nginx').hasMatch(kind)) {
    return '$ip - - [$time+00:00] "GET /guides/${index % 30} HTTP/1.1" 200 ${ms * 91} "-" "Mozilla/5.0"';
  }
  return switch (index % 11) {
    3 => '$time.120Z WARN  Slow response from inventory service (${ms * 9} ms), will retry',
    7 => '$time.431Z ERROR Could not send receipt for order ${100000 + index % 9000}: connect ETIMEDOUT $ip:587',
    9 => '$time.431Z INFO  Job "sync-stock" finished in $ms ms (${index % 90} items)',
    _ => '$time.${'$ms'.padLeft(3, '0')}Z INFO  GET /products/${index % 400} 200 in $ms ms',
  };
}
