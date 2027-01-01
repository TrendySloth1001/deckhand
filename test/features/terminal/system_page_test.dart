import 'dart:io';

import 'package:deckhand/core/router.dart';
import 'package:deckhand/core/ssh/ssh.dart';
import 'package:deckhand/core/ssh/ssh_commands.dart';
import 'package:deckhand/features/servers/data/location.dart';
import 'package:deckhand/features/servers/data/system_specs.dart';
import 'package:flutter/material.dart';

import 'support.dart';

final _server = 'servermain'.padRight(24, '0');

const specsOutput = '''
@virt
kvm
@maker
QEMU
@product
Standard PC
@processor
model name	: Example(R) Core(TM) 9000
@threads
8
@cores
4
@memory
MemTotal:       16000000 kB
SwapTotal:       2000000 kB
SwapFree:        1500000 kB
Balloon:         4000000 kB
@blocks
8000000
128
@disks
NAME="sda" SIZE="1000000000000" ROTA="1" TYPE="disk"
NAME="zram0" SIZE="8000000000" ROTA="0" TYPE="disk"
NAME="sr0" SIZE="2000000000" ROTA="1" TYPE="rom"
@drives
Filesystem 1024-blocks Used Available Capacity Mounted on
tmpfs 800000 1000 799000 1% /run
/dev/sda2 200000000 90000000 110000000 45% /
/dev/sda2 200000000 90000000 110000000 45% /var/lib/docker
/dev/sda1 1000000 500000 500000 50% /boot
@os
PRETTY_NAME="Example Linux 24"
@kernel
6.8.0
@arch
x86_64
@name
main
@zone
Etc/UTC
@docker
29.0.0
@limits
/web-1 17179869184 2000000000
/worker-1 8589934592 0
/queue-1 0 0
''';

void main() {
  test('everything the server says is understood', () {
    final s = parseSystemSpecs(specsOutput);
    expect((s.kind, s.host, s.processor), ('Virtual machine', 'KVM', 'Example Core 9000'));
    expect((s.threads, s.cores, s.os, s.zone, s.docker), (8, 4, 'Example Linux 24', 'Etc/UTC', '29.0.0'));
    expect((s.memGiven, s.memTotal, s.memTaken), (16 << 30, 16000000 * 1024, 4000000 * 1024));
    expect((s.swapUsed, s.swapTotal), (500000 * 1024, 2000000 * 1024));
    // Compressed memory and the CD are not disks, and a drive in two folders counts once.
    expect((s.diskGiven, s.diskReady, s.diskUsed), (1000000000000, 201000000 * 1024, 90500000 * 1024));
    expect((s.memPromised, s.unlimited, s.limits.first.cpus), (24 << 30, 1, 2.0));
  });

  test('what is missing stays unknown', () {
    for (final out in ['', 'nonsense', '@memory\n@blocks\nzz\n@cores\n0\n@limits\n/web -1 0\n@disks\nNAME="sda"']) {
      final s = parseSystemSpecs(out);
      expect((s.kind, s.threads, s.cores, s.memGiven, s.memTotal), ('Server', null, null, null, null));
      expect((s.diskGiven, s.diskReady, s.limits.length, s.memPromised), (null, null, 0, 0));
    }
  });

  test('only public addresses are ever looked up', () {
    bool public(String a) => isPublicAddress(InternetAddress(a));
    for (final a in [
      '10.0.0.1',
      '172.20.0.1',
      '192.168.1.1',
      '127.0.0.1',
      '169.254.1.1',
      '100.100.0.1',
      '::1',
      'fd00::1',
      'fe80::1',
    ]) {
      expect(public(a), isFalse, reason: a);
    }
    expect((public('9.9.9.9'), public('172.32.0.1'), public('2620:fe::fe')), (true, true, true));
  });

  test('a strange answer about the location is refused', () {
    expect(Place.parse([1]), isNull);
    expect(Place.parse({'success': false, 'city': 'X'}), isNull);
    expect(Place.parse({'success': true}), isNull);
    final p = Place.parse({
      'city': 'Town',
      'region': 'Town',
      'country': 'Land',
      'connection': {'isp': 'Net'},
    })!;
    expect((p.name, p.company), ('Town, Land', 'Net'));
    expect(Place.parse(p.toJson())!.name, 'Town, Land');
  });

  test('the command only reads', () {
    expect(systemSpecsCommand, isNot(matches(RegExp(r'\b(rm|mv|tee|dd|mkfs|docker (run|stop|rm))\b'))));
  });

  terminalTest('without SSH the page offers to set it up', (b) async {
    b.app.read(routerProvider).go(Routes.server(_server, tab: 'system'));
    await settle(b.tester);
    expect(find.text('Set up SSH'), findsOneWidget);
  });

  for (final (name, size, scale, brightness) in const [
    ('phone', Size(390, 2600), 1.0, Brightness.light),
    ('narrow and large', Size(320, 5200), 2.0, Brightness.dark),
    ('tablet', Size(1100, 1500), 1.0, Brightness.dark),
  ]) {
    terminalTest('given, used and limits are shown: $name', size: size, textScale: scale, brightness: brightness, (
      b,
    ) async {
      b.ssh.answers['@limits'] = const SshResult(0, specsOutput, '');
      await b.setUp(_server);
      b.app.read(routerProvider).go(Routes.server(_server, tab: 'system'));
      await settle(b.tester, rounds: 20);
      expect(b.tester.takeException(), isNull);
      expect(find.text('Virtual machine'), findsOneWidget);
      expect(find.textContaining('Allowed together'), findsOneWidget);
      expect(find.textContaining('has taken back 3.8 GB'), findsOneWidget);
      expect(find.textContaining('not set up for files'), findsOneWidget);
      // Nobody outside is asked before the button is tapped.
      expect(placesAsked, isEmpty);
      await b.tap('Find location');
      expect(placesAsked, ['server.example.com']);
      expect(find.text('Town, Land'), findsOneWidget);
      expect(find.text('Find location'), findsNothing);
    });
  }
}
