import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dart_ssh.dart';
import 'phone_key.dart';
import 'ssh.dart';

/// The key a server proves itself with.
@immutable
class HostKey {
  const HostKey({required this.type, required this.fingerprint});

  /// The name SSH uses for it, for example ssh-ed25519.
  final String type;

  /// As `ssh-keygen -l` prints it: SHA256:…
  final String fingerprint;

  String get label => type.contains('ed25519')
      ? 'ED25519'
      : type.startsWith('ecdsa')
      ? 'ECDSA'
      : type.contains('rsa')
      ? 'RSA'
      : type;

  @override
  bool operator ==(Object other) => other is HostKey && other.fingerprint == fingerprint;
  @override
  int get hashCode => fingerprint.hashCode;
}

/// Makes connections. Behind an interface so that tests need no server.
abstract interface class SshConnector {
  /// Asks the server for its key and hangs up, before anything about this phone is sent.
  Future<HostKey> readHostKey(SshTarget target);

  /// Logs in, but only if the server proves itself with [trusted]. Throws [SshException].
  Future<SshConnection> connect(SshTarget target, {required HostKey trusted, required PhoneKey key});

  /// Logs in once with a [password], only if the server proves itself with [trusted], and allows [key] there.
  /// The password is not kept.
  Future<void> allowKey(SshTarget target, {required HostKey trusted, required PhoneKey key, required String password});
}

abstract interface class SshConnection {
  Future<SshResult> run(String command, {Duration timeout});

  /// A terminal running [command], or the person's own shell.
  Future<SshShell> shell({String? command, required int columns, required int rows});

  /// Completes when the connection has ended for any reason. Never fails.
  Future<void> get done;
  void close();
}

abstract interface class SshShell {
  /// Ends when the shell has ended.
  Stream<Uint8List> get output;

  /// Known once [output] has ended, if the server said so.
  int? get exitCode;
  void write(Uint8List data);
  void resize(int columns, int rows, int pixelWidth, int pixelHeight);
  void close();
}

/// Any failure as something that can be shown. The original text is left out: it can hold addresses and names.
SshException toSshException(Object error) => error is SshException
    ? error
    : error is FormatException
    ? SshException(SshErrorKind.refused, error.message)
    : const SshException(SshErrorKind.disconnected, 'The connection to the server was lost.');

final sshConnectorProvider = Provider<SshConnector>((_) => const DartSshConnector());
