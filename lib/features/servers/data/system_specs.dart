import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ssh/ssh.dart';
import '../../../core/ssh/ssh_commands.dart';
import '../../../core/ssh/ssh_pool.dart';

/// What a container may use. Null means it has no limit.
@immutable
class ContainerLimit {
  const ContainerLimit(this.name, {this.memory, this.cpus});
  final String name;
  final int? memory;
  final double? cpus;
}

/// What a server is made of. Null means the server didn't say, never zero.
@immutable
class SystemSpecs {
  const SystemSpecs({
    this.virt,
    this.maker,
    this.product,
    this.processor,
    this.threads,
    this.cores,
    this.memGiven,
    this.memTotal,
    this.memTaken,
    this.swapTotal,
    this.swapUsed,
    this.disks = const [],
    this.diskReady,
    this.diskUsed,
    this.os,
    this.kernel,
    this.arch,
    this.hostName,
    this.zone,
    this.docker,
    this.limits = const [],
  });

  /// In the words of systemd-detect-virt, where `none` is a real machine.
  final String? virt;
  final String? maker, product, processor;
  final int? threads, cores;

  /// The memory the machine was built with, what the system has of it, and what the host took back for now.
  final int? memGiven, memTotal, memTaken;
  final int? swapTotal, swapUsed;
  final List<({String name, int size, bool? spins})> disks;

  /// On every drive with files, together.
  final int? diskReady, diskUsed;
  final String? os, kernel, arch, hostName, zone, docker;
  final List<ContainerLimit> limits;

  int? get diskGiven => disks.isEmpty ? null : disks.fold<int>(0, (n, d) => n + d.size);
  bool get isReal => virt == 'none';

  /// Together for everything that has a limit.
  int get memPromised => limits.fold(0, (n, l) => n + (l.memory ?? 0));
  int get unlimited => limits.where((l) => l.memory == null).length;

  String get kind => switch (virt) {
    null => 'Server',
    'none' => 'Physical machine',
    'lxc' || 'lxc-libvirt' || 'openvz' || 'docker' || 'podman' || 'systemd-nspawn' => 'Container',
    _ => 'Virtual machine',
  };

  /// What the virtual machine runs on.
  String? get host => switch (virt) {
    null || 'none' => null,
    'microsoft' => 'Microsoft Hyper-V',
    'kvm' || 'qemu' => 'KVM',
    'vmware' => 'VMware',
    'xen' => 'Xen',
    'oracle' => 'VirtualBox',
    'amazon' => 'Amazon EC2',
    'google' => 'Google Compute Engine',
    'apple' => 'Apple Virtualization',
    'parallels' => 'Parallels',
    'lxc' || 'lxc-libvirt' => 'LXC',
    'openvz' => 'OpenVZ',
    final other => other,
  };
}

/// The answer to `systemSpecsCommand`.
SystemSpecs parseSystemSpecs(String out) {
  final parts = <String, List<String>>{};
  var lines = <String>[];
  for (final line in const LineSplitter().convert(out)) {
    if (line.startsWith('@')) {
      lines = parts[line.trim()] = [];
    } else if (line.trim().isNotEmpty) {
      lines.add(line.trim());
    }
  }
  List<String> all(String part) => parts['@$part'] ?? const [];
  String? text(String part) => all(part).firstOrNull;
  int? number(String? s) => switch (int.tryParse(s ?? '')) {
    final int n when n > 0 => n,
    _ => null,
  };
  int? memory(String name) {
    for (final l in all('memory')) {
      final m = RegExp('^$name:\\s+(\\d{1,15}) kB\$').firstMatch(l);
      if (m != null) return int.parse(m[1]!) * 1024;
    }
    return null;
  }

  final total = memory('MemTotal');
  final block = int.tryParse(all('blocks').firstOrNull ?? '', radix: 16),
      blocks = number(all('blocks').elementAtOrNull(1));
  final built = block == null || blocks == null ? null : block * blocks;
  final swap = memory('SwapTotal'), swapFree = memory('SwapFree');

  final disks = [
    for (final l in all('disks'))
      if (RegExp(r'^NAME="([^"]+)" SIZE="(\d{1,18})" ROTA="([01]?)" TYPE="disk"$').firstMatch(l) case final m?)
        // Compressed memory, network drives that are not connected and old floppy drives are not disks.
        if (!RegExp(r'^(zram|ram|loop|nbd|fd)\d').hasMatch(m[1]!) && int.parse(m[2]!) >= 1 << 30)
          (name: m[1]!, size: int.parse(m[2]!), spins: m[3]!.isEmpty ? null : m[3] == '1'),
  ];

  // The same drive can be there under several folders.
  final drives = <String, ({int total, int used})>{};
  for (final l in all('drives')) {
    final m = RegExp(r'^(/dev/\S+)\s+(\d{1,15})\s+(\d{1,15})\s+-?\d+\s').firstMatch(l);
    if (m == null || m[1]!.startsWith('/dev/loop')) continue;
    drives[m[1]!] = (total: int.parse(m[2]!) * 1024, used: int.parse(m[3]!) * 1024);
  }

  return SystemSpecs(
    virt: text('virt'),
    maker: text('maker'),
    product: text('product'),
    processor: text('processor')?.split(':').last.trim().replaceAll(RegExp(r'\((R|TM|r|tm)\)'), ''),
    threads: number(text('threads')),
    cores: number(text('cores')),
    // Less than the system has would be a misunderstanding.
    memGiven: built != null && total != null && built >= total ? built : null,
    memTotal: total,
    memTaken: memory('Balloon'),
    swapTotal: swap == 0 ? null : swap,
    swapUsed: swap == null || swap == 0 || swapFree == null || swapFree > swap ? null : swap - swapFree,
    disks: disks,
    diskReady: drives.isEmpty ? null : drives.values.fold<int>(0, (n, d) => n + d.total),
    diskUsed: drives.isEmpty ? null : drives.values.fold<int>(0, (n, d) => n + d.used),
    os: text('os')?.split('=').last.replaceAll('"', ''),
    kernel: text('kernel'),
    arch: text('arch'),
    hostName: text('name'),
    zone: text('zone'),
    docker: text('docker'),
    limits: [
      for (final l in all('limits'))
        if (RegExp(r'^/?([a-zA-Z0-9][a-zA-Z0-9_.-]*) (\d{1,18}) (\d{1,18})$').firstMatch(l) case final m?)
          ContainerLimit(m[1]!, memory: number(m[2]), cpus: number(m[3]) == null ? null : int.parse(m[3]!) / 1e9),
    ],
  );
}

final systemSpecsProvider = FutureProvider.autoDispose.family<SystemSpecs, String>((ref, uuid) async {
  final lease = await ref.watch(sshConnectionProvider(uuid)).open();
  try {
    final specs = parseSystemSpecs((await lease.connection.run(systemSpecsCommand)).stdout);
    if (specs.memTotal == null && specs.threads == null) {
      throw const SshException(
        SshErrorKind.refused,
        "This server didn't say what it is made of. It may not run Linux.",
      );
    }
    return specs;
  } finally {
    lease.release();
  }
});
