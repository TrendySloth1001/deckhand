import 'package:intl/intl.dart';

String timeAgo(DateTime? d, {DateTime? now}) {
  if (d == null) return 'never';
  final s = (now ?? DateTime.now()).difference(d).inSeconds;
  if (s < 0) return dateTime(d);
  if (s < 45) return 'just now';
  if (s < 3600) return '${(s / 60).ceil()} min ago';
  if (s < 86400) return '${s ~/ 3600} h ago';
  if (s < 86400 * 30) return '${s ~/ 86400} d ago';
  return DateFormat.yMMMd().format(d);
}

String dateTime(DateTime? d) => d == null ? '–' : DateFormat('d MMM y, HH:mm').format(d);

String duration(Duration? d) {
  if (d == null || d.isNegative) return '–';
  if (d.inSeconds < 60) return '${d.inSeconds}s';
  if (d.inMinutes < 60) return '${d.inMinutes}m ${d.inSeconds % 60}s';
  return '${d.inHours}h ${d.inMinutes % 60}m';
}

String bytes(num? b) {
  if (b == null) return '–';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var v = b.toDouble(), i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  return '${v >= 100 || i == 0 ? v.round() : v.toStringAsFixed(1)} ${units[i]}';
}

String percent(num? p) => p == null ? '–' : '${p.round()}%';
String count(int n, String one, [String? many]) => '$n ${n == 1 ? one : many ?? '${one}s'}';
String shortCommit(String? c) => c == null || c == 'HEAD' ? 'latest' : (c.length > 7 ? c.substring(0, 7) : c);
