import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/json.dart';
import '../auth/session.dart';
import '../storage/secure_store.dart';
import 'ssh.dart';
import 'ssh_commands.dart';
import 'ssh_connector.dart';

/// What this phone knows about reaching one server.
@immutable
class SshSetup {
  const SshSetup({required this.target, this.hostKey, this.trustedAt, this.worked = false});
  final SshTarget target;

  /// Only ever set after the person has seen the fingerprint and agreed.
  final HostKey? hostKey;
  final DateTime? trustedAt;

  /// Logging in has worked at least once with these details.
  final bool worked;

  bool get ready => hostKey != null && worked;

  /// The user and the server, for people to read.
  String get place => '${target.user}@${target.host}${target.port == 22 ? '' : ', port ${target.port}'}';

  /// Changes whenever an open connection no longer fits.
  (String, int, String, String?) get route => (target.host, target.port, target.user, hostKey?.fingerprint);

  static SshSetup? decode(String serverUuid, String raw) {
    try {
      final j = jsonDecode(raw) as Json;
      final key = j.object('hostKey');
      return SshSetup(
        target: SshTarget(
          serverUuid: serverUuid,
          host: j['host'] as String,
          port: j['port'] as int,
          user: j['user'] as String,
        ),
        hostKey: key == null ? null : HostKey(type: key['type'] as String, fingerprint: key['fingerprint'] as String),
        trustedAt: key?.date('at'),
        worked: j['worked'] == true,
      );
    } catch (_) {
      // Unreadable means setting up again, which asks about the host key again too.
      return null;
    }
  }

  String encode() => jsonEncode({
    'host': target.host,
    'port': target.port,
    'user': target.user,
    'worked': worked,
    if (hostKey != null)
      'hostKey': {
        'type': hostKey!.type,
        'fingerprint': hostKey!.fingerprint,
        'at': trustedAt?.toUtc().toIso8601String(),
      },
  });
}

final sshSetupProvider = AsyncNotifierProvider.family<SshSetupController, SshSetup?, String>(SshSetupController.new);

/// Sets up, checks and forgets SSH for one server. Kept apart for each Coolify the phone is signed in to.
class SshSetupController extends AsyncNotifier<SshSetup?> {
  SshSetupController(this.serverUuid);
  final String serverUuid;
  String? _connection;

  /// Keys are this, the id of the connection, a dot, and the uuid of the server.
  static const storagePrefix = 'ssh.server.v1.';
  String get _key => '$storagePrefix$_connection.$serverUuid';

  @override
  Future<SshSetup?> build() async {
    _connection = ref.watch(sessionProvider.select((s) => s.value?.active?.id));
    if (_connection == null) return null;
    final raw = await ref.watch(secureStoreProvider).read(_key);
    return raw == null ? null : SshSetup.decode(serverUuid, raw);
  }

  Future<void> _save(SshSetup next) async {
    await ref.read(secureStoreProvider).write(_key, next.encode());
    state = AsyncData(next);
  }

  Future<void> saveTarget({required String host, required int port, required String user}) async {
    if (!isHost(host)) throw const FormatException('Enter a host name or an IP address, without ssh:// or a port.');
    if (port < 1 || port > 65535) throw const FormatException('The port must be between 1 and 65535.');
    if (!isUserName(user)) throw const FormatException('Enter the name of a user on the server.');
    final old = await future;
    // Another address is another machine, so its key has to be confirmed again.
    final sameMachine = old != null && old.target.host == host && old.target.port == port;
    await _save(
      SshSetup(
        target: SshTarget(serverUuid: serverUuid, host: host, port: port, user: user),
        hostKey: sameMachine ? old.hostKey : null,
        trustedAt: sameMachine ? old.trustedAt : null,
        worked: sameMachine && old.worked && old.target.user == user,
      ),
    );
  }

  /// The key the server shows right now. Nothing is trusted or kept by asking.
  Future<HostKey> readHostKey() async => ref.read(sshConnectorProvider).readHostKey((await _needed()).target);

  /// Call only after the person has agreed to this exact fingerprint.
  Future<void> trust(HostKey key) async {
    final s = await _needed();
    await _save(SshSetup(target: s.target, hostKey: key, trustedAt: DateTime.now(), worked: s.worked));
  }

  /// Logging in worked with exactly these details.
  Future<void> markWorking(SshSetup tried) async {
    final s = await _needed();
    if (s.route != tried.route) return;
    await _save(SshSetup(target: s.target, hostKey: s.hostKey, trustedAt: s.trustedAt, worked: true));
  }

  Future<void> forget() async {
    await ref.read(secureStoreProvider).delete(_key);
    state = const AsyncData(null);
  }

  Future<SshSetup> _needed() async => await future ?? (throw notSetUp);
}

const notSetUp = SshException(SshErrorKind.notSetUp, 'Set up SSH for this server first.');
