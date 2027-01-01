import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

import 'phone_key.dart';
import 'ssh.dart';
import 'ssh_commands.dart';
import 'ssh_connector.dart';

/// No SHA-1, no CBC, no finite-field key exchange. AES-GCM comes first because the Terrapin attack
/// (CVE-2023-48795) doesn't affect it, even on a server that lacks the fix.
/// The [known] kind of host key is asked for first, so that a server adding another kind isn't taken for a new server.
SSHAlgorithms strongAlgorithms({String? known}) {
  const hostKeys = [
    SSHHostkeyType.ed25519,
    SSHHostkeyType.ecdsa256,
    SSHHostkeyType.ecdsa384,
    SSHHostkeyType.ecdsa521,
    SSHHostkeyType.rsaSha512,
    SSHHostkeyType.rsaSha256,
  ];
  return SSHAlgorithms(
    kex: const [
      SSHKexType.mlkem768x25519,
      SSHKexType.x25519Rfc,
      SSHKexType.x25519,
      SSHKexType.nistp256,
      SSHKexType.nistp384,
      SSHKexType.nistp521,
    ],
    hostkey: [
      for (final k in hostKeys)
        if (k.name == known) k,
      for (final k in hostKeys)
        if (k.name != known) k,
    ],
    cipher: const [
      SSHCipherType.aes256gcm,
      SSHCipherType.aes128gcm,
      SSHCipherType.chacha20poly1305,
      SSHCipherType.aes256ctr,
      SSHCipherType.aes128ctr,
    ],
    mac: const [SSHMacType.hmacSha256Etm, SSHMacType.hmacSha512Etm],
  );
}

typedef SshDial = Future<SSHSocket> Function(String host, int port, {Duration? timeout});

class DartSshConnector implements SshConnector {
  const DartSshConnector({this.dial = SSHSocket.connect});
  final SshDial dial;
  static const _patience = Duration(seconds: 15);

  Future<SSHSocket> _dial(SshTarget t) async {
    try {
      return await dial(t.host, t.port, timeout: _patience);
    } catch (_) {
      throw SshException(
        SshErrorKind.unreachable,
        "Can't reach ${t.host} on port ${t.port}. Check the address, the port and the server's firewall.",
      );
    }
  }

  @override
  Future<HostKey> readHostKey(SshTarget target) async {
    HostKey? seen;
    final client = SSHClient(
      await _dial(target),
      username: target.user,
      algorithms: strongAlgorithms(),
      preferredAuthMethods: const [],
      keepAliveInterval: null,
      handshakeTimeout: _patience,
      onVerifyHostKey: (type, fingerprint) {
        seen = HostKey(type: type, fingerprint: utf8.decode(fingerprint));
        // Hang up here: nobody has said yet that this is the right server.
        return false;
      },
    );
    Object? error;
    try {
      await client.authenticated;
    } catch (e) {
      error = e;
    } finally {
      client.close().ignore();
    }
    return seen ?? (throw _explain(error, target));
  }

  @override
  Future<SshConnection> connect(SshTarget target, {required HostKey trusted, required PhoneKey key}) async =>
      _DartConnection(await _login(target, trusted, key: key));

  @override
  Future<void> allowKey(
    SshTarget target, {
    required HostKey trusted,
    required PhoneKey key,
    required String password,
  }) async {
    final connection = _DartConnection(await _login(target, trusted, password: password));
    try {
      final r = await connection.run(allowKeyCommand(key.publicKey));
      if (r.exitCode != 0) {
        throw const SshException(
          SshErrorKind.refused,
          "The password works, but the server didn't let Deckhand add the key.",
        );
      }
    } finally {
      connection.close();
    }
  }

  /// With either a key or a password. The server's own key is checked before either is used.
  Future<SSHClient> _login(SshTarget target, HostKey trusted, {PhoneKey? key, String? password}) async {
    var changed = false;
    // A second try with the same password would only count as another wrong one.
    final tried = <String>{};
    String? once() => password != null && tried.add(password) ? password : null;
    final client = SSHClient(
      await _dial(target),
      username: target.user,
      algorithms: strongAlgorithms(known: trusted.type),
      identities: [?key?.identity],
      onPasswordRequest: password == null ? null : once,
      // Some servers ask for the password as a question. Anything else, such as a code, isn't answered.
      onUserInfoRequest: password == null
          ? null
          : (r) {
              if (r.prompts.isEmpty) return const [];
              final p = r.prompts.length == 1 && !r.prompts.single.echo ? once() : null;
              return p == null ? null : [p];
            },
      preferredAuthMethods: password == null
          ? const [SSHAuthMethod.publicKey]
          : const [SSHAuthMethod.password, SSHAuthMethod.keyboardInteractive],
      keepAliveInterval: null,
      handshakeTimeout: _patience,
      authTimeout: _patience,
      onVerifyHostKey: (type, fingerprint) {
        final same = HostKey(type: type, fingerprint: utf8.decode(fingerprint)) == trusted;
        changed = !same;
        return same;
      },
    );
    try {
      await client.authenticated;
    } catch (e) {
      client.close().ignore();
      if (changed) {
        throw const SshException(
          SshErrorKind.hostKeyChanged,
          "This server's key has changed, so Deckhand did not connect. Open its SSH settings to review the new key.",
        );
      }
      if (password != null && e is SSHAuthFailError) {
        throw SshException(
          SshErrorKind.refused,
          "The server didn't accept this password for ${target.user}. Some servers don't allow passwords at all: "
          'then run the command below on the server.',
        );
      }
      throw _explain(e, target);
    }
    return client;
  }

  static SshException _explain(Object? e, SshTarget t) {
    if (e is SSHAuthFailError) {
      return SshException(
        SshErrorKind.refused,
        "The server doesn't accept this phone's key for ${t.user}. Run the setup command on the server as ${t.user}, then try again.",
      );
    }
    final reason = e is SSHAuthAbortError ? e.reason : e;
    // A StateError inside means that the two sides have no method in common.
    if (reason is SSHInternalError || reason is SSHHandshakeError || reason is SSHHostkeyError) {
      return const SshException(
        SshErrorKind.refused,
        "Couldn't agree on a secure connection. The server's SSH may be too old, or this port isn't SSH.",
      );
    }
    return const SshException(
      SshErrorKind.unreachable,
      'The server closed the connection before login. Try again in a moment.',
    );
  }
}

class _DartConnection implements SshConnection {
  _DartConnection(this._client) {
    _client.done.then((_) => _ended(), onError: (_) => _ended());
    _alive = Timer.periodic(const Duration(seconds: 20), (_) async {
      try {
        await _client.ping().timeout(const Duration(seconds: 15));
      } catch (_) {
        // The phone moved to another network, or the server is gone: say so now, not minutes later.
        close();
      }
    });
  }

  final SSHClient _client;
  late final Timer _alive;
  final _done = Completer<void>();

  void _ended() {
    _alive.cancel();
    if (!_done.isCompleted) _done.complete();
  }

  @override
  Future<void> get done => _done.future;

  @override
  void close() {
    _client.close().ignore();
    _client.socket.destroy();
    _ended();
  }

  @override
  Future<SshResult> run(String command, {Duration timeout = const Duration(seconds: 20)}) async {
    SSHSession? session;
    Future<SshResult> go() async {
      final s = session = await _client.execute(command);
      final out = _collect(s.stdout), err = _collect(s.stderr);
      final texts = await Future.wait([out, err]);
      return SshResult(await s.waitForExit(timeout: const Duration(seconds: 2)) ?? -1, texts[0], texts[1]);
    }

    try {
      return await go().timeout(timeout);
    } on TimeoutException {
      session?.close();
      throw const SshException(SshErrorKind.disconnected, 'The server took too long to answer.');
    } catch (e) {
      throw toSshException(e);
    }
  }

  /// A few megabytes is far more than any command here prints.
  static Future<String> _collect(Stream<Uint8List> stream) async {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      if (bytes.length < 4 << 20) bytes.add(chunk);
    }
    return utf8.decode(bytes.takeBytes(), allowMalformed: true);
  }

  @override
  Future<SshShell> shell({String? command, required int columns, required int rows}) async {
    final pty = SSHPtyConfig(width: columns, height: rows);
    try {
      final opening = command == null ? _client.shell(pty: pty) : _client.execute(command, pty: pty);
      return _DartShell(await opening.timeout(const Duration(seconds: 20)), done);
    } catch (e) {
      if (e is SSHChannelRequestError || e is SSHChannelOpenError) {
        throw const SshException(SshErrorKind.refused, 'The server refused to open a terminal.');
      }
      throw toSshException(e);
    }
  }
}

class _DartShell implements SshShell {
  _DartShell(this._session, Future<void> connectionDone) {
    _subs = [
      _session.stdout.listen(_out.add, onError: (_) => _end(), onDone: _end),
      _session.stderr.listen(_out.add, onError: (_) {}),
    ];
    connectionDone.then((_) => _end());
  }

  final SSHSession _session;
  late final List<StreamSubscription<Uint8List>> _subs;
  late final _out = StreamController<Uint8List>(
    onPause: () => _each((s) => s.pause()),
    onResume: () => _each((s) => s.resume()),
  );

  void _each(void Function(StreamSubscription<Uint8List>) f) => _subs.forEach(f);

  void _end() {
    if (_out.isClosed) return;
    _each((s) => s.cancel());
    _out.close();
  }

  @override
  Stream<Uint8List> get output => _out.stream;
  @override
  int? get exitCode => _session.exitCode;

  @override
  void write(Uint8List data) {
    if (!_out.isClosed) _session.write(data);
  }

  @override
  void resize(int columns, int rows, int pixelWidth, int pixelHeight) {
    if (!_out.isClosed) _session.resizeTerminal(columns, rows, pixelWidth, pixelHeight);
  }

  @override
  void close() {
    _session.close();
    _end();
  }
}
