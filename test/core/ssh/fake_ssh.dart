import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:deckhand/core/ssh/phone_key.dart';
import 'package:deckhand/core/ssh/ssh.dart';
import 'package:deckhand/core/ssh/ssh_connector.dart';

const firstKey = HostKey(type: 'ssh-ed25519', fingerprint: 'SHA256:firstfirstfirstfirstfirstfirstfirstfirst123');
const otherKey = HostKey(type: 'ssh-ed25519', fingerprint: 'SHA256:otherotherotherotherotherotherotherother456');

/// A server that exists only in memory. It checks the host key the way the real connector does.
class FakeSsh implements SshConnector {
  HostKey hostKey = firstKey;
  SshException? failure;

  /// Keys that authorized_keys would hold. Null accepts every key.
  Set<String>? allowedKeys;
  final connections = <FakeConnection>[];
  final targets = <SshTarget>[];
  int hostKeyReads = 0;

  /// Answers by a part of the command.
  final answers = <String, SshResult>{'': const SshResult(0, '', '')};
  final commands = <String>[];

  @override
  Future<HostKey> readHostKey(SshTarget target) async {
    hostKeyReads++;
    if (failure != null) throw failure!;
    return hostKey;
  }

  @override
  Future<SshConnection> connect(SshTarget target, {required HostKey trusted, required PhoneKey key}) async {
    targets.add(target);
    if (failure != null) throw failure!;
    if (trusted != hostKey) throw const SshException(SshErrorKind.hostKeyChanged, "This server's key has changed.");
    if (allowedKeys?.contains(key.publicKey) == false) {
      throw const SshException(SshErrorKind.refused, "The server doesn't accept this phone's key.");
    }
    final c = FakeConnection(this);
    connections.add(c);
    return c;
  }

  final passwords = <String>[];
  String password = 'right';

  @override
  Future<void> allowKey(
    SshTarget target, {
    required HostKey trusted,
    required PhoneKey key,
    required String password,
  }) async {
    passwords.add(password);
    if (trusted != hostKey) throw const SshException(SshErrorKind.hostKeyChanged, "This server's key has changed.");
    if (password != this.password) throw const SshException(SshErrorKind.refused, "didn't accept this password");
    (allowedKeys ??= {}).add(key.publicKey);
  }

  int get open => connections.where((c) => !c.closed).length;
  List<FakeShell> get shells => [for (final c in connections) ...c.shells];
}

class FakeConnection implements SshConnection {
  FakeConnection(this.server);
  final FakeSsh server;
  final shells = <FakeShell>[];
  final _done = Completer<void>();
  bool get closed => _done.isCompleted;

  @override
  Future<void> get done => _done.future;

  @override
  void close() {
    if (closed) return;
    _done.complete();
    for (final s in shells) {
      s.end();
    }
  }

  @override
  Future<SshResult> run(String command, {Duration timeout = const Duration(seconds: 20)}) async {
    if (closed) throw const SshException(SshErrorKind.disconnected, 'The connection to the server was lost.');
    server.commands.add(command);
    return server.answers.entries.where((e) => command.contains(e.key)).last.value;
  }

  @override
  Future<SshShell> shell({String? command, required int columns, required int rows}) async {
    final s = FakeShell(command, columns, rows);
    shells.add(s);
    return s;
  }
}

class FakeShell implements SshShell {
  FakeShell(this.command, this.columns, this.rows);
  final String? command;
  int columns, rows;
  final _out = StreamController<Uint8List>();
  final typed = StringBuffer();
  bool get closed => _out.isClosed;

  void say(String text) => _out.add(utf8.encode(text));
  void end([int? code]) {
    exitCode = code;
    if (!_out.isClosed) _out.close();
  }

  @override
  int? exitCode;
  @override
  Stream<Uint8List> get output => _out.stream;
  @override
  void write(Uint8List data) => typed.write(utf8.decode(data));
  @override
  void resize(int columns, int rows, int pixelWidth, int pixelHeight) {
    this.columns = columns;
    this.rows = rows;
  }

  @override
  void close() => end();
}

/// What a small server prints for `serverUsageCommand`.
String usageOutput({int busy = 400, int idle = 600, bool twice = false, int received = 1000, double up = 93784.25}) =>
    '''
${twice ? '@cpu0\ncpu  0 0 0 0 0 0 0 0 0 0\n' : ''}@cpu
cpu  $busy 0 0 $idle 0 0 0 0 0 0
@memory
MemTotal:        8000000 kB
MemAvailable:    6000000 kB
@disk
Filesystem     1024-blocks     Used Available Capacity Mounted on
/dev/sda1        100000000 25000000  70000000      27% /
@load
0.52 0.40 0.30 1/234 5678
@uptime
$up 180000.11
@net
eth0\t00000000\t010200C0\t0003\t0\t0\t0\t00000000\t0\t0\t0
Inter-|   Receive                                                |  Transmit
 face |bytes    packets errs drop fifo frame compressed multicast|bytes    packets errs drop fifo colls carrier compressed
    lo: 999999 1 0 0 0 0 0 0 999999 1 0 0 0 0 0 0
  eth0: $received 1 0 0 0 0 0 0 ${received * 2} 1 0 0 0 0 0 0
''';

const containerUsageOutput =
    '{"Name":"storefront-abc","CPUPerc":"12.50%","MemUsage":"256MiB / 2GiB"}\n'
    '{"Name":"postgres-def","CPUPerc":"--","MemUsage":"-- / --"}\n';

const containersOutput =
    '{"Names":"storefront-abc","Image":"example/storefront:1","Status":"Up 2 hours (healthy)","State":"running"}\n'
    '{"Names":"postgres-def","Image":"postgres:17","Status":"Up 3 days","State":"running"}\n'
    r'{"Names":"evil$(reboot)","Image":"x","Status":"Up","State":"running"}'
    '\n';
