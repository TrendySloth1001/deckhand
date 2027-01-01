/// The app's SSH connection, used by the terminal and for live usage.
/// Other sections use only what is in this file.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/app_lock.dart';
import 'ssh_pool.dart';
import 'ssh_setup.dart';
import 'usage_reader.dart';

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
  const ServerUsage({
    required this.at,
    this.cpuPercent,
    this.memUsed,
    this.memTotal,
    this.diskUsed,
    this.diskTotal,
    this.load1,
    this.uptime,
    this.netIn,
    this.netOut,
  });
  final DateTime at;
  final double? cpuPercent;
  final int? memUsed, memTotal, diskUsed, diskTotal;
  final double? load1;

  /// Bytes each second since the reading before, on the interface that leads to the internet.
  final double? netIn, netOut;
  final Duration? uptime;
}

@immutable
class ContainerUsage {
  const ContainerUsage({required this.name, this.cpuPercent, this.memUsed, this.memLimit});
  final String name;
  final double? cpuPercent;
  final int? memUsed, memLimit;
}

/// All running containers at one moment.
typedef ContainersAt = ({DateTime at, List<ContainerUsage> containers});

@immutable
class UsageHistory {
  const UsageHistory({this.samples = const [], this.containerSamples = const []});

  /// Oldest first, for a graph. Only what was read while the app was open.
  final List<ServerUsage> samples;

  /// Oldest first too, but read less often.
  final List<ContainersAt> containerSamples;
  List<ContainerUsage> get containers => containerSamples.lastOrNull?.containers ?? const [];

  /// One container's readings. Null where it wasn't running.
  List<ContainerUsage?> of(String container) => [
    for (final s in containerSamples) s.containers.where((c) => c.name == container).firstOrNull,
  ];
  ServerUsage? get latest => samples.isEmpty ? null : samples.last;
}

/// Whether SSH has been set up for this server on this phone.
final sshReadyProvider = FutureProvider.autoDispose.family<bool, String>(
  (ref, serverUuid) async => (await ref.watch(sshSetupProvider(serverUuid).future))?.ready ?? false,
);

/// Live usage, read every few seconds while watched. Fails with [SshException].
final usageProvider = StreamProvider.autoDispose.family<UsageHistory, String>((ref, serverUuid) {
  // Only an address and key that have worked are used here, and only while the app is open and in front.
  final ready = ref.watch(sshSetupProvider(serverUuid).select((s) => s.hasValue ? s.value?.ready ?? false : null));
  if (ready == null) return const Stream.empty();
  if (!ready) {
    return Stream.error(const SshException(SshErrorKind.notSetUp, 'Set up SSH for this server to see live usage.'));
  }
  final reader = UsageReader(
    open: ref.watch(sshConnectionProvider(serverUuid)).open,
    memory: ref.watch(usageMemoryProvider(serverUuid)),
  );
  var inFront = true;
  void update() => reader.allowed = inFront && ref.read(appLockProvider) == AppLockState.unlocked;
  final life = AppLifecycleListener(
    onHide: () {
      inFront = false;
      update();
    },
    onShow: () {
      inFront = true;
      update();
    },
  );
  ref.listen(appLockProvider, (_, _) => update());
  ref.onDispose(life.dispose);
  ref.onDispose(reader.dispose);
  update();
  return reader.stream;
});
