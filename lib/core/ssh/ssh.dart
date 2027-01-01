/// The app's SSH connection, used by the terminal and for live usage.
/// Other sections use only what is in this file.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where to connect for one Coolify server. Kept per server, because the address Coolify
/// uses (often host.docker.internal) is usually not one a phone can reach.
@immutable
class SshTarget {
  const SshTarget({required this.serverUuid, required this.host, required this.port, required this.user});
  final String serverUuid;
  final String host;
  final int port;
  final String user;
}

@immutable
class SshResult {
  const SshResult(this.exitCode, this.stdout, this.stderr);
  final int exitCode;
  final String stdout;
  final String stderr;
}

enum SshErrorKind { notSetUp, unreachable, refused, hostKeyChanged, disconnected }

class SshException implements Exception {
  const SshException(this.kind, this.message);
  final SshErrorKind kind;
  final String message;
  @override
  String toString() => message;
}

/// One reading of a whole server. Null means unknown, never zero.
@immutable
class ServerUsage {
  const ServerUsage({required this.at, this.cpuPercent, this.memUsed, this.memTotal, this.diskUsed, this.diskTotal, this.load1, this.uptime});
  final DateTime at;
  final double? cpuPercent;
  final int? memUsed, memTotal, diskUsed, diskTotal;
  final double? load1;
  final Duration? uptime;
}

@immutable
class ContainerUsage {
  const ContainerUsage({required this.name, this.cpuPercent, this.memUsed, this.memLimit});
  final String name;
  final double? cpuPercent;
  final int? memUsed, memLimit;
}

@immutable
class UsageHistory {
  const UsageHistory({this.samples = const [], this.containers = const []});

  /// Oldest first, for a graph. Only what was read while the app was open.
  final List<ServerUsage> samples;
  final List<ContainerUsage> containers;
  ServerUsage? get latest => samples.isEmpty ? null : samples.last;
}

/// Whether SSH has been set up for this server on this phone.
final sshReadyProvider = FutureProvider.autoDispose.family<bool, String>((ref, serverUuid) async => false);

/// Live usage, read every few seconds while watched. Fails with [SshException].
final usageProvider = StreamProvider.autoDispose.family<UsageHistory, String>(
  (ref, serverUuid) => Stream.error(const SshException(SshErrorKind.notSetUp, 'Set up SSH for this server to see live usage.')),
);
