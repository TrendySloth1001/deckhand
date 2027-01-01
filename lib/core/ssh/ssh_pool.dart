import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'phone_key.dart';
import 'ssh.dart';
import 'ssh_connector.dart';
import 'ssh_setup.dart';

/// The one connection to a server that the terminal, the container list and live usage share.
final sshConnectionProvider = Provider.family<SharedConnection, String>((ref, serverUuid) {
  final shared = SharedConnection(() async {
    final setup = await ref.read(sshSetupProvider(serverUuid).future);
    final trusted = setup?.hostKey;
    final key = trusted == null ? null : await ref.read(phoneKeysProvider).load();
    // Without a host key that someone has confirmed, nothing connects.
    if (setup == null || trusted == null || key == null) throw notSetUp;
    return ref.read(sshConnectorProvider).connect(setup.target, trusted: trusted, key: key);
  });
  ref.listen(sshSetupProvider(serverUuid), (before, after) {
    if (!after.isLoading && before?.value?.route != after.value?.route) shared.reset();
  });
  ref.onDispose(shared.reset);
  return shared;
});

/// Opens the connection for the first user and closes it a little after the last one.
class SharedConnection {
  SharedConnection(this._connect, {this.linger = const Duration(seconds: 10)});
  final Future<SshConnection> Function() _connect;
  final Duration linger;

  Future<SshConnection>? _current;
  Timer? _idle;
  int _users = 0;

  Future<SshLease> open() async {
    _users++;
    _idle?.cancel();
    try {
      return SshLease._(this, await (_current ??= _start()));
    } catch (e) {
      _leave(now: false);
      throw toSshException(e);
    }
  }

  Future<SshConnection> _start() {
    late final Future<SshConnection> mine;
    void clear() {
      if (identical(_current, mine)) _current = null;
    }

    mine = Future.microtask(() async {
      try {
        final c = await _connect();
        if (!identical(_current, mine)) {
          // The setup changed while this was connecting.
          c.close();
          throw const SshException(SshErrorKind.disconnected, 'The SSH settings changed. Try again.');
        }
        c.done.then((_) => clear());
        return c;
      } catch (_) {
        clear();
        rethrow;
      }
    });
    return mine;
  }

  void _leave({required bool now}) {
    _users--;
    if (_users > 0) return;
    _idle?.cancel();
    if (now) {
      reset();
    } else if (_current != null) {
      _idle = Timer(linger, reset);
    }
  }

  /// Hangs up, whoever is using it.
  void reset() {
    _idle?.cancel();
    final old = _current;
    _current = null;
    old?.then((c) => c.close(), onError: (_) {});
  }
}

/// A share in the connection. Give it back with [release].
class SshLease {
  SshLease._(this._owner, this.connection);
  final SharedConnection _owner;
  final SshConnection connection;
  bool _released = false;

  /// With [now], the connection doesn't wait for someone else to need it.
  void release({bool now = false}) {
    if (_released) return;
    _released = true;
    _owner._leave(now: now);
  }
}
