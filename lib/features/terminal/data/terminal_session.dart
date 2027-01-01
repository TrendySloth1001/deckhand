import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:xterm/xterm.dart';

import '../../../core/ssh/ssh.dart';
import '../../../core/ssh/ssh_commands.dart';
import '../../../core/ssh/ssh_connector.dart';
import '../../../core/ssh/ssh_pool.dart';
import 'calm_terminal.dart';
import 'input.dart';

enum ShellPhase { connecting, open, ended }

/// One shell, with what it has printed. It goes on while the person looks at other screens.
class TerminalSession extends ChangeNotifier {
  TerminalSession({
    required this.id,
    required this.serverUuid,
    required this.serverName,
    required this.container,
    this.number = 1,
    required Future<SshLease> Function() open,
  }) : _open = open {
    terminal
      ..onOutput = _typed
      ..onResize = (w, h, pw, ph) => _shell?.resize(w, h, pw, ph);
  }

  final String id;
  final String serverUuid;
  final String serverName;
  final String? container;

  /// Tells several in the same place apart.
  final int number;
  final opened = DateTime.now();
  String? _name;
  final Future<SshLease> Function() _open;

  final terminal = CalmTerminal();
  final controller = TerminalController();

  /// Changes whenever something was printed.
  final printed = ValueNotifier(0);

  ShellPhase phase = ShellPhase.connecting;

  /// Why it ended.
  SshException? problem;
  bool ctrl = false, alt = false;

  /// Set by the screen, to ask before text with line breaks goes through.
  void Function(String text)? onRunningPaste;

  SshLease? _lease;
  SshShell? _shell;
  StreamSubscription<String>? _output;
  int _round = 0;
  bool _closed = false;

  String get title => _name ?? (number == 1 ? _where : '$_where ($number)');
  String get _where => container ?? serverName;
  String get name => _name ?? '';

  /// An empty name brings the usual title back.
  void rename(String name) {
    final n = name.trim();
    _name = n.isEmpty ? null : n;
    notifyListeners();
  }

  /// What is on the last line with something on it, as a hint of what goes on here.
  String get lastLine {
    final lines = terminal.buffer.lines;
    for (var i = lines.length - 1; i >= 0 && i >= lines.length - 200; i--) {
      final text = lines[i].getText().trim();
      if (text.isNotEmpty) return text;
    }
    return '';
  }

  /// What [title] doesn't say: the server, and with a name of its own the container too.
  String get place => switch ((_name, container)) {
    (null, null) => 'Server',
    (_, null) || (null, _) => serverName,
    (_, final c?) => '$c · $serverName',
  };

  Future<void> start() async {
    if (_closed) return;
    final again = problem != null;
    _hangUp();
    final round = ++_round;
    // A program that was cut off leaves the screen the way it had set it.
    if (again) terminal.write('\x1b[?1049l\x1b[?1l\x1b>\x1b[?1000;1002;1003;1006;2004l\x1b[?25h\x1b[0m\r\n');
    _set(ShellPhase.connecting);
    try {
      final command = container == null ? null : containerShellCommand(container!);
      final lease = await _open();
      if (round != _round) return lease.release();
      _lease = lease;
      final w = terminal.viewWidth, h = terminal.viewHeight;
      final shell = await lease.connection.shell(command: command, columns: w, rows: h);
      if (round != _round) return shell.close();
      _shell = shell;
      if (terminal.viewWidth != w || terminal.viewHeight != h) {
        shell.resize(terminal.viewWidth, terminal.viewHeight, 0, 0);
      }
      final since = DateTime.now();
      _output = const Utf8Decoder(allowMalformed: true)
          .bind(shell.output)
          .listen(
            (text) {
              terminal.write(text);
              printed.value++;
            },
            onDone: () {
              if (round == _round) _end(_why(shell.exitCode, DateTime.now().difference(since)));
            },
          );
      _set(ShellPhase.open);
    } catch (e) {
      if (round == _round) _end(toSshException(e));
    }
  }

  SshException _why(int? code, Duration lasted) {
    if (code == null) return const SshException(SshErrorKind.disconnected, 'The connection was closed.');
    // Later on these codes only mean that the last command wasn't found.
    if (container != null && (code == 126 || code == 127) && lasted < const Duration(seconds: 3)) {
      return const SshException(SshErrorKind.refused, 'This container has no shell to open.');
    }
    return const SshException(SshErrorKind.disconnected, 'The session has ended.');
  }

  void _end(SshException why) {
    _hangUp();
    problem = why;
    _set(ShellPhase.ended);
  }

  void _hangUp() {
    _output?.cancel();
    _output = null;
    _shell?.close();
    _shell = null;
    _lease?.release();
    _lease = null;
  }

  void _set(ShellPhase next) {
    phase = next;
    if (next != ShellPhase.ended) problem = null;
    ctrl = alt = false;
    notifyListeners();
  }

  /// Ends it for good.
  void close() {
    _closed = true;
    _round++;
    _hangUp();
    phase = ShellPhase.ended;
  }

  void toggle({bool ctrl = false, bool alt = false}) {
    if (ctrl) this.ctrl = !this.ctrl;
    if (alt) this.alt = !this.alt;
    notifyListeners();
  }

  void _typed(String data) {
    // Some keyboards paste by themselves, past the Paste button.
    if (data.length > 1 && runsOnPaste(data)) return onRunningPaste?.call(data);
    final held = withModifiers(data, ctrl: ctrl, alt: alt);
    _send(held ?? (data == '\n' ? '\r' : data));
    if (held != null) {
      ctrl = alt = false;
      notifyListeners();
    }
  }

  void paste(String text) {
    final clean = cleanPaste(text);
    _send(terminal.bracketedPasteMode ? '\x1b[200~$clean\x1b[201~' : clean);
  }

  void _send(String data) => _shell?.write(Uint8List.fromList(utf8.encode(data)));

  String? get selectedText {
    final range = controller.selection;
    if (range == null) return null;
    final lines = terminal.buffer.getText(range).split('\n');
    final text = lines.map((l) => l.trimRight()).join('\n');
    return text.isEmpty ? null : text;
  }
}
