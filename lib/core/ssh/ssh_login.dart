import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'old_keys.dart';
import 'phone_key.dart';
import 'ssh.dart';
import 'ssh_commands.dart';
import 'ssh_pool.dart';
import 'ssh_setup.dart';

final sshLoginProvider = Provider.family<SshLogin, String>(SshLogin.new);

/// The two steps of setting up that need to be logged in.
class SshLogin {
  SshLogin(this._ref, this._serverUuid);
  final Ref _ref;
  final String _serverUuid;

  /// Logs in once to see that everything works.
  Future<void> check() async {
    final setup = await _ref.read(sshSetupProvider(_serverUuid).future);
    if (setup == null) throw notSetUp;
    await _run('true');
    await _ref.read(sshSetupProvider(_serverUuid).notifier).markWorking(setup);
    // Signed out and back in: this server is in use again, so it isn't one to clean up.
    await _dropOld(setup);
  }

  Future<void> _dropOld(SshSetup? setup) async {
    final key = await _ref.read(phoneKeysProvider).load();
    if (key != null && setup != null) await _ref.read(oldKeysProvider.notifier).drop(key.publicKey, setup.place);
  }

  Future<void> removeKeyFromServer() async {
    final key = await _ref.read(phoneKeysProvider).load();
    if (key == null) return;
    final r = await _run(removeKeyCommand(key.publicKey));
    if (r.exitCode != 0) {
      throw const SshException(SshErrorKind.refused, "The server didn't let Deckhand remove the key. Nothing changed.");
    }
    await _dropOld(await _ref.read(sshSetupProvider(_serverUuid).future));
  }

  Future<SshResult> _run(String command) async {
    final lease = await _ref.read(sshConnectionProvider(_serverUuid)).open();
    try {
      return await lease.connection.run(command);
    } finally {
      lease.release();
    }
  }
}
