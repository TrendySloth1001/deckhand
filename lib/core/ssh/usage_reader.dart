import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ssh.dart';
import 'ssh_commands.dart';
import 'ssh_connector.dart';
import 'ssh_pool.dart';
import 'ssh_setup.dart';
import 'usage_parser.dart';

/// What was read from a server, kept while moving between screens. Starts again when the SSH settings change.
final usageMemoryProvider = Provider.family<UsageMemory, String>((ref, serverUuid) {
  ref.watch(sshSetupProvider(serverUuid).select((s) => s.value?.route));
  return UsageMemory();
});

class UsageMemory {
  static const keep = Duration(minutes: 30);

  /// Counters older than this would hide what is happening now behind an average.
  static const _fresh = Duration(seconds: 30);

  UsageHistory history = const UsageHistory();
  CpuCounters? _cpu;
  NetCounters? _net;
  DateTime? containersAt;

  bool hasFreshCounters(DateTime now) =>
      _cpu != null && history.latest != null && now.difference(history.latest!.at) < _fresh;

  void addServer(String out, DateTime now) {
    final fresh = hasFreshCounters(now);
    final r = parseServerUsage(out, at: now, before: fresh ? _cpu : null, netBefore: fresh ? _net : null);
    _cpu = r.cpu;
    _net = r.net;
    final samples = [
      for (final s in history.samples)
        if (now.difference(s.at) < keep) s,
      r.usage,
    ];
    history = UsageHistory(samples: List.unmodifiable(samples), containerSamples: history.containerSamples);
  }

  void addContainers(String out, DateTime now) {
    containersAt = now;
    history = UsageHistory(
      samples: history.samples,
      containerSamples: List.unmodifiable([
        for (final s in history.containerSamples)
          if (now.difference(s.at) < keep) s,
        (at: now, containers: List<ContainerUsage>.unmodifiable(parseContainerUsage(out))),
      ]),
    );
  }
}

/// Reads a server's usage again and again, but only while someone listens and [allowed] is true.
class UsageReader {
  UsageReader({
    required this.open,
    required this.memory,
    this.every = const Duration(seconds: 5),
    this.containersEvery = const Duration(seconds: 15),
    this.now = DateTime.now,
  });

  final Future<SshLease> Function() open;
  final UsageMemory memory;
  final Duration every;

  /// Less often, because `docker stats` takes seconds and some work on the server.
  final Duration containersEvery;
  final DateTime Function() now;

  late final _out = StreamController<UsageHistory>(onListen: _sync, onPause: _sync, onResume: _sync, onCancel: _sync);
  bool _allowed = false;
  bool _disposed = false;
  bool _running = false;
  bool _readingContainers = false;

  /// Goes up with every start and stop, so that a late answer knows it is no longer wanted.
  int _round = 0;
  int _failures = 0;
  Timer? _timer;
  SshLease? _lease;

  Stream<UsageHistory> get stream => _out.stream;

  set allowed(bool v) {
    _allowed = v;
    _sync();
  }

  void dispose() {
    _disposed = true;
    _sync();
    _out.close();
  }

  void _sync() {
    final wanted = _allowed && !_disposed && _out.hasListener && !_out.isPaused;
    if (wanted == _running) return;
    _running = wanted;
    _round++;
    if (wanted) {
      if (memory.history.samples.isNotEmpty) _out.add(memory.history);
      _failures = 0;
      _read(_round);
    } else {
      _timer?.cancel();
      // Out of sight the phone may freeze the app at any moment, so hang up at once.
      _hangUp(now: !_allowed);
    }
  }

  void _hangUp({bool now = false}) {
    _lease?.release(now: now);
    _lease = null;
  }

  Future<void> _read(int round) async {
    var wait = every;
    try {
      var lease = _lease;
      if (lease == null) {
        lease = await open();
        if (round != _round) return lease.release(now: !_allowed);
        _lease = lease;
      }
      final r = await lease.connection.run(serverUsageCommand(twice: !memory.hasFreshCounters(now())));
      if (round != _round) return;
      memory.addServer(r.stdout, now());
      _failures = 0;
      _out.add(memory.history);
      unawaited(_readContainers(round, lease));
    } catch (e) {
      if (round != _round) return;
      _hangUp(now: true);
      final problem = toSshException(e);
      _out.addError(problem);
      // Trying these again changes nothing until the person has done something.
      if (problem.kind != SshErrorKind.disconnected && problem.kind != SshErrorKind.unreachable) return;
      wait = Duration(seconds: math.min(60, 10 * ++_failures));
    }
    _timer = Timer(wait, () => _read(round));
  }

  Future<void> _readContainers(int round, SshLease lease) async {
    final last = memory.containersAt;
    if (_readingContainers || (last != null && now().difference(last) < containersEvery)) return;
    _readingContainers = true;
    try {
      final r = await lease.connection.run(containerUsageCommand, timeout: const Duration(seconds: 30));
      memory.containersAt = now();
      if (round != _round || r.exitCode != 0) return;
      memory.addContainers(r.stdout, now());
      _out.add(memory.history);
    } catch (_) {
      // Without Docker the server's own numbers are still worth showing.
      memory.containersAt = now();
    } finally {
      _readingContainers = false;
    }
  }
}
