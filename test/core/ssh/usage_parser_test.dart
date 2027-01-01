import 'package:deckhand/core/ssh/usage_parser.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_ssh.dart';

void main() {
  final at = DateTime(2027);

  test('reads a whole answer', () {
    final r = parseServerUsage(usageOutput(twice: true), at: at);
    final u = r.usage;
    expect(u.cpuPercent, closeTo(40, 0.01));
    expect(u.memTotal, 8000000 * 1024);
    expect(u.memUsed, 2000000 * 1024);
    expect(u.diskTotal, 100000000 * 1024);
    expect(u.diskUsed, 25000000 * 1024);
    expect(u.load1, 0.52);
    expect(u.uptime, const Duration(seconds: 93784));
  });

  test('compares with the reading before', () {
    final a = parseServerUsage(usageOutput(), at: at);
    expect(a.usage.cpuPercent, isNull);
    final b = parseServerUsage(usageOutput(busy: 500, idle: 700), at: at, before: a.cpu);
    expect(b.usage.cpuPercent, closeTo(50, 0.01));
    // After a restart the counters begin again.
    expect(parseServerUsage(usageOutput(busy: 1, idle: 2), at: at, before: b.cpu).usage.cpuPercent, isNull);
  });

  test('network speed comes from two readings of the interface that leads to the internet', () {
    final a = parseServerUsage(usageOutput(received: 1000, up: 100), at: at);
    expect((a.net!.interface, a.net!.received, a.net!.sent), ('eth0', 1000, 2000));
    expect(a.usage.netIn, isNull);
    final b = parseServerUsage(usageOutput(received: 6000, up: 105), at: at, netBefore: a.net);
    expect((b.usage.netIn, b.usage.netOut), (1000, 2000));
    // After a restart the counters begin again.
    expect(parseServerUsage(usageOutput(received: 5, up: 3), at: at, netBefore: b.net).usage.netIn, isNull);
    // No route to the internet.
    expect(parseServerUsage('@uptime\n5 5\n@net\n\nlo: 1 1 1 1 1 1 1 1 1 1', at: at).net, isNull);
  });

  test('waiting for the disk counts as idle, and guests are not counted twice', () {
    final a = CpuCounters.parse('cpu 0 0 0 0 0 0 0 0 0 0');
    final b = CpuCounters.parse('cpu 50 0 0 25 25 0 0 0 50 0');
    expect(CpuCounters.busy(a, b), closeTo(50, 0.01));
  });

  test('anything strange is unknown, never zero', () {
    for (final out in [
      '',
      'bash: command not found',
      '@cpu\n@memory\n@disk\n@load\n@uptime',
      '@cpu\ncpu x y z w\n@memory\nMemTotal: lots\n@disk\nnothing here\n@load\n-1\n@uptime\nNaN',
      '@memory\nMemTotal: 10 kB\nMemAvailable: 20 kB\n@disk\n/dev/x 10 20 0 99% /',
    ]) {
      final u = parseServerUsage(out, at: at).usage;
      expect([u.cpuPercent, u.memUsed, u.diskUsed, u.load1, u.uptime], everyElement(isNull), reason: out);
    }
  });

  test('a disk with a space in its name still reads', () {
    const out = '@disk\nFilesystem 1024-blocks Used Available Capacity Mounted on\nmy pool/data 1000 400 600 40% /\n';
    expect(parseServerUsage(out, at: at).usage.diskUsed, 400 * 1024);
  });

  test('reads containers', () {
    final c = parseContainerUsage('warning: something\n$containerUsageOutput{broken\n{"Name":5}\n');
    expect(c.map((e) => e.name), ['storefront-abc', 'postgres-def']);
    expect(c.first.cpuPercent, 12.5);
    expect(c.first.memUsed, 256 << 20);
    expect(c.first.memLimit, 2 << 30);
    expect([c.last.cpuPercent, c.last.memUsed, c.last.memLimit], everyElement(isNull));
  });

  test('reads sizes', () {
    expect(parseSize('0B'), 0);
    expect(parseSize('1.5kB'), 1500);
    expect(parseSize('1.5KiB'), 1536);
    expect(parseSize('1.944GiB'), (1.944 * (1 << 30)).round());
    for (final bad in ['', '--', 'MiB', '-5MiB', '5', '5 apples', '1e9MiB']) {
      expect(parseSize(bad), isNull, reason: bad);
    }
  });
}
