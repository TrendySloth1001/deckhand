/// Reads what the server printed. Every function answers null for anything it doesn't recognise:
/// a wrong number on a graph is worse than a gap.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'ssh.dart';

/// The processor's counters since the server started.
@immutable
class CpuCounters {
  const CpuCounters(this.total, this.idle);
  final int total;
  final int idle;

  /// From the `cpu` line of /proc/stat.
  static CpuCounters? parse(String line) {
    final parts = line.trim().split(RegExp(r'\s+'));
    if (parts.first != 'cpu' || parts.length < 5) return null;
    // Guest time, after the eighth, is already counted in user time.
    final n = [for (final p in parts.skip(1).take(8)) int.tryParse(p)];
    if (n.any((v) => v == null || v < 0)) return null;
    final waiting = n.length > 4 ? n[4]! : 0;
    return CpuCounters(n.fold(0, (a, b) => a + b!), n[3]! + waiting);
  }

  /// How busy it was between two readings. Null if the counters didn't move or went back, as after a restart.
  static double? busy(CpuCounters? before, CpuCounters? after) {
    if (before == null || after == null) return null;
    final total = after.total - before.total, idle = after.idle - before.idle;
    if (total <= 0 || idle < 0) return null;
    return (100 * (1 - idle / total)).clamp(0, 100).toDouble();
  }
}

/// What the interface that leads to the internet has carried since the server started.
@immutable
class NetCounters {
  const NetCounters({required this.interface, required this.received, required this.sent, required this.seconds});
  final String interface;
  final int received, sent;

  /// The server's own clock, because the phone's readings arrive with a delay that varies.
  final double seconds;

  static NetCounters? parse(List<String>? lines, double? seconds) {
    // The first line is from the routing table, and the others are from /proc/net/dev.
    final name = lines?.firstOrNull?.trim().split(RegExp(r'\s+')).first ?? '';
    if (name.isEmpty || seconds == null) return null;
    for (final l in lines!.skip(1)) {
      final colon = l.indexOf(':');
      if (colon < 0 || l.substring(0, colon).trim() != name) continue;
      final n = [for (final p in l.substring(colon + 1).trim().split(RegExp(r'\s+'))) int.tryParse(p)];
      if (n.length < 9 || n[0] == null || n[8] == null) return null;
      return NetCounters(interface: name, received: n[0]!, sent: n[8]!, seconds: seconds);
    }
    return null;
  }

  /// Null if there is nothing to compare with, as after a restart.
  static ({double received, double sent})? speed(NetCounters? before, NetCounters? after) {
    if (before == null || after == null || before.interface != after.interface) return null;
    final s = after.seconds - before.seconds;
    final received = after.received - before.received, sent = after.sent - before.sent;
    return s <= 0 || received < 0 || sent < 0 ? null : (received: received / s, sent: sent / s);
  }
}

/// The answer to `serverUsageCommand`, and the counters to compare the next one with.
({ServerUsage usage, CpuCounters? cpu, NetCounters? net}) parseServerUsage(
  String out, {
  required DateTime at,
  CpuCounters? before,
  NetCounters? netBefore,
}) {
  final parts = <String, List<String>>{};
  var lines = <String>[];
  for (final line in const LineSplitter().convert(out)) {
    if (line.startsWith('@')) {
      lines = parts[line.trim()] = [];
    } else {
      lines.add(line);
    }
  }
  String? first(String part) => parts[part]?.firstOrNull;
  final cpu = CpuCounters.parse(first('@cpu') ?? '');
  final total = _memory(parts['@memory'], 'MemTotal'), available = _memory(parts['@memory'], 'MemAvailable');
  final disk = _disk(parts['@disk']);
  final uptime = _positive(first('@uptime'));
  final net = NetCounters.parse(parts['@net'], uptime), speed = NetCounters.speed(netBefore, net);
  return (
    cpu: cpu,
    net: net,
    usage: ServerUsage(
      at: at,
      cpuPercent: CpuCounters.busy(CpuCounters.parse(first('@cpu0') ?? '') ?? before, cpu),
      memTotal: total,
      memUsed: total == null || available == null || available > total ? null : total - available,
      diskUsed: disk?.used,
      diskTotal: disk?.total,
      load1: _positive(first('@load')),
      netIn: speed?.received,
      netOut: speed?.sent,
      uptime: switch (uptime) {
        null => null,
        final s => Duration(seconds: s.floor()),
      },
    ),
  );
}

/// The first number on a line.
double? _positive(String? line) {
  final n = double.tryParse((line ?? '').trim().split(' ').first);
  return n == null || !n.isFinite || n < 0 ? null : n;
}

/// A line such as `MemTotal:  8000000 kB`, in bytes.
int? _memory(List<String>? lines, String name) {
  for (final l in lines ?? const <String>[]) {
    final m = RegExp('^$name:\\s+(\\d{1,15}) kB\$').firstMatch(l.trim());
    if (m != null) return int.parse(m[1]!) * 1024;
  }
  return null;
}

/// The last line of `df -kP /`: device, size, used, free, percentage, folder.
({int used, int total})? _disk(List<String>? lines) {
  final m = RegExp(r'\s(\d{1,15})\s+(\d{1,15})\s+-?\d+\s+\S+\s+/$').firstMatch(lines?.lastOrNull?.trimRight() ?? '');
  if (m == null) return null;
  final total = int.parse(m[1]!) * 1024, used = int.parse(m[2]!) * 1024;
  return total == 0 || used > total ? null : (used: used, total: total);
}

/// Each line that is a JSON object; Docker prints one for each container.
List<Map<String, dynamic>> jsonLines(String out) {
  final found = <Map<String, dynamic>>[];
  for (final line in const LineSplitter().convert(out)) {
    if (!line.startsWith('{')) continue;
    try {
      found.add(jsonDecode(line) as Map<String, dynamic>);
    } on FormatException {
      continue;
    }
  }
  return found;
}

/// The answer to `containerUsageCommand`.
List<ContainerUsage> parseContainerUsage(String out) => [
  for (final j in jsonLines(out))
    if (j['Name'] case final String name when name.isNotEmpty && name != '--')
      () {
        final memory = '${j['MemUsage'] ?? ''}'.split('/');
        final cpu = double.tryParse('${j['CPUPerc'] ?? ''}'.replaceAll('%', '').trim());
        return ContainerUsage(
          name: name,
          cpuPercent: cpu == null || !cpu.isFinite || cpu < 0 ? null : cpu,
          memUsed: parseSize(memory.first),
          memLimit: memory.length == 2 ? parseSize(memory[1]) : null,
        );
      }(),
];

/// Docker's sizes, such as `12.5MiB` or `1.2GB`, in bytes.
int? parseSize(String text) {
  final m = RegExp(r'^(\d+(?:\.\d+)?)\s*([kKMGTP]?)(i?)B$').firstMatch(text.trim());
  if (m == null) return null;
  final step = m[3] == 'i' ? 1024 : 1000;
  var v = double.parse(m[1]!);
  for (var i = 'KMGTP'.indexOf(m[2]!.toUpperCase()); m[2]!.isNotEmpty && i >= 0; i--) {
    v *= step;
  }
  return v.isFinite && v < 1e18 ? v.round() : null;
}
