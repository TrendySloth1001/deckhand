import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/app_lock.dart';
import '../../../core/auth/session.dart';
import '../../../core/ssh/ssh_commands.dart';
import '../../../core/ssh/ssh_pool.dart';
import '../../../core/storage/prefs.dart';
import 'servers.dart';
import 'terminal_session.dart';

/// Every open terminal, oldest first. All of them close when the app locks or another Coolify is chosen.
final terminalsProvider = NotifierProvider<Terminals, List<TerminalSession>>(Terminals.new);

class Terminals extends Notifier<List<TerminalSession>> {
  /// Servers usually allow ten on one connection, and usage needs some of them.
  static const most = 6;
  List<TerminalSession> _all = const [];
  int _count = 0;

  @override
  List<TerminalSession> build() {
    ref.listen(appLockProvider, (_, s) {
      if (s == AppLockState.locked) closeAll();
    });
    ref.listen(sessionProvider.select((s) => s.value?.active?.id), (_, _) => closeAll());
    ref.onDispose(() {
      for (final s in _all) {
        s.close();
      }
    });
    return _all = const [];
  }

  /// Null if the phone's owner didn't confirm.
  Future<TerminalSession?> open(TerminalServer server, String? container) async {
    if (container != null && !isContainerName(container)) {
      throw const FormatException("This container's name isn't valid.");
    }
    if (!server.terminalOn) throw const FormatException('Terminals are turned off for this server in Coolify.');
    if (_all.length >= most) throw const FormatException('Too many sessions are open. Close one first.');
    if (!await _confirm(server.name)) return null;
    final taken = {
      for (final s in _all)
        if (s.serverUuid == server.uuid && s.container == container) s.number,
    };
    var number = 1;
    while (taken.contains(number)) {
      number++;
    }
    final session = TerminalSession(
      number: number,
      id: '${++_count}',
      serverUuid: server.uuid,
      serverName: server.name,
      container: container,
      open: ref.read(sshConnectionProvider(server.uuid)).open,
    );
    state = _all = [..._all, session];
    session.start();
    return session;
  }

  Future<void> reconnect(TerminalSession session) async {
    if (await _confirm(session.serverName) && _all.contains(session)) await session.start();
  }

  Future<bool> _confirm(String server) async {
    final ok = await ref.read(appLockProvider.notifier).confirm('Open a terminal on $server');
    // The app may have locked while the phone was asking.
    return ok && ref.read(appLockProvider) == AppLockState.unlocked;
  }

  void close(TerminalSession session) {
    session.close();
    state = _all = [
      for (final s in _all)
        if (s != session) s,
    ];
  }

  void closeAll() {
    if (_all.isEmpty) return;
    for (final s in _all) {
      s.close();
    }
    state = _all = const [];
  }
}

final terminalTextSizeProvider = NotifierProvider<TerminalTextSize, double>(TerminalTextSize.new);

class TerminalTextSize extends Notifier<double> {
  static const _key = 'terminal.letters';
  static const sizes = [9, 10, 11, 12, 13, 14, 16, 18, 20, 24];
  static const smallest = 5.0, largest = 28.0;

  @override
  double build() => ref.watch(prefsProvider).getDouble(_key) ?? 12;

  /// In steps, because each size makes programs draw their screen again.
  void set(double size) {
    final s = (size.clamp(smallest, largest) * 4).round() / 4;
    if (s == state) return;
    state = s;
    ref.read(prefsProvider).setDouble(_key, s);
  }

  /// The largest letters with which [columns] fit in [width]. A letter is 0.6 as wide as its size.
  static double fitting(int columns, double width) => ((width - 12) / columns / 0.6 * 4).floorToDouble() / 4;
}
