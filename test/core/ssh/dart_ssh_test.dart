import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:dartssh2/dartssh2.dart';
import 'package:deckhand/core/ssh/dart_ssh.dart';
import 'package:deckhand/core/ssh/phone_key.dart';
import 'package:deckhand/core/ssh/ssh.dart';
import 'package:deckhand/core/ssh/ssh_commands.dart';
import 'package:flutter_test/flutter_test.dart';

import 'tiny_server.dart';

Future<OpenSSHEd25519KeyPair> keyPair(int n) async {
  final seed = List.filled(32, n);
  final public = (await (await Ed25519().newKeyPairFromSeed(seed)).extractPublicKey()).bytes;
  return OpenSSHEd25519KeyPair(Uint8List.fromList(public), Uint8List.fromList([...seed, ...public]), '');
}

Matcher fails(SshErrorKind kind) => throwsA(isA<SshException>().having((e) => e.kind, 'kind', kind));

void main() {
  const target = SshTarget(serverUuid: 's', host: 'server.example.com', port: 22, user: 'deploy');
  late TinyServer server;
  late DartSshConnector connector;
  late PhoneKey key;

  setUp(() async {
    server = TinyServer(hostKey: await keyPair(1));
    connector = DartSshConnector(dial: server.dial);
    key = await PhoneKey.fromSeed(List.filled(32, 7));
    server.allowed.add(key.publicKey.split(' ').last);
  });

  test('reads the host key without logging in', () async {
    final seen = await connector.readHostKey(target);
    final blob = server.hostKey.toPublicKey().encode();
    final expected = base64.encode((await Sha256().hash(blob)).bytes).replaceAll('=', '');
    expect(seen.fingerprint, 'SHA256:$expected');
    expect(seen.type, 'ssh-ed25519');
    await pumpEventQueue();
    expect(server.logins, isEmpty);
  });

  test('logs in with the phone key and runs a command', () async {
    final c = await connector.connect(target, trusted: await connector.readHostKey(target), key: key);
    expect(server.logins, ['deploy publickey']);
    final r = await c.run('uptime');
    expect(r.stdout, 'out of uptime');
    expect(r.exitCode, 4);
    c.close();
    await c.done;
    await expectLater(c.run('uptime'), fails(SshErrorKind.disconnected));
  });

  test('tells a server with another key nothing', () async {
    final trusted = await connector.readHostKey(target);
    server.hostKey = await keyPair(2);
    await expectLater(connector.connect(target, trusted: trusted, key: key), fails(SshErrorKind.hostKeyChanged));
    await pumpEventQueue();
    expect(server.logins, isEmpty);
  });

  test('says when the key is not allowed, and never offers a password', () async {
    final trusted = await connector.readHostKey(target);
    server.allowed.clear();
    await expectLater(connector.connect(target, trusted: trusted, key: key), fails(SshErrorKind.refused));
    expect(server.logins, ['deploy publickey']);
  });

  test('adds the key with a password, which is tried once and only on the right server', () async {
    final trusted = await connector.readHostKey(target);
    Future<void> allow(String password) => connector.allowKey(target, trusted: trusted, key: key, password: password);
    server
      ..password = 'right'
      ..exitCode = 0;
    await allow('right');
    expect(server.logins, ['deploy password']);
    expect(server.commands, [allowKeyCommand(key.publicKey)]);
    server.logins.clear();
    await expectLater(allow('wrong'), fails(SshErrorKind.refused));
    expect(server.logins, ['deploy password']);
    server.logins.clear();
    server.hostKey = await keyPair(2);
    await expectLater(allow('right'), fails(SshErrorKind.hostKeyChanged));
    await pumpEventQueue();
    expect(server.logins, isEmpty);
  });

  test('a command that hangs ends with an error', () async {
    final c = await connector.connect(target, trusted: await connector.readHostKey(target), key: key);
    await expectLater(c.run('hang', timeout: const Duration(milliseconds: 50)), fails(SshErrorKind.disconnected));
    expect((await c.run('uptime')).stdout, 'out of uptime');
    c.close();
  });

  test('opens a terminal, types, resizes and ends', () async {
    final c = await connector.connect(target, trusted: await connector.readHostKey(target), key: key);
    final shell = await c.shell(columns: 50, rows: 20);
    expect(server.size, (50, 20));
    final out = StringBuffer();
    final ended = shell.output.cast<List<int>>().transform(utf8.decoder).forEach(out.write);
    shell.resize(80, 30, 0, 0);
    shell.write(utf8.encode('exit\r'));
    await ended;
    expect(server.size, (80, 30));
    expect(server.typed.toString(), 'exit\r');
    expect(out.toString(), 'welcome\r\nyou typed exit\r');
    expect(shell.exitCode, 3);
    shell.write(utf8.encode('late'));
    shell.close();
    c.close();
  });

  test('a terminal ends when the connection is lost', () async {
    final c = await connector.connect(target, trusted: await connector.readHostKey(target), key: key);
    final shell = await c.shell(command: 'top', columns: 50, rows: 20);
    final ended = shell.output.drain<void>();
    server.drop();
    await ended.timeout(const Duration(seconds: 2));
    await c.done.timeout(const Duration(seconds: 2));
    expect(server.commands, ['top']);
    expect(shell.exitCode, isNull);
  });

  test('refuses a server that only knows weak methods', () async {
    for (final weak in const [
      SSHAlgorithms(kex: [SSHKexType.dh14Sha1], hostkey: [SSHHostkeyType.ed25519]),
      SSHAlgorithms(kex: [SSHKexType.x25519], hostkey: [SSHHostkeyType.rsaSha1]),
      SSHAlgorithms(kex: [SSHKexType.x25519], hostkey: [SSHHostkeyType.ed25519], cipher: [SSHCipherType.aes256cbc]),
      SSHAlgorithms(
        kex: [SSHKexType.x25519],
        hostkey: [SSHHostkeyType.ed25519],
        cipher: [SSHCipherType.aes256ctr],
        mac: [SSHMacType.hmacSha1],
      ),
    ]) {
      final old = DartSshConnector(
        dial: TinyServer(hostKey: await keyPair(1), algorithms: weak).dial,
      );
      await expectLater(old.readHostKey(target), fails(SshErrorKind.refused));
    }
  });

  test('offers nothing weak, and asks for the known kind of key first', () {
    final a = strongAlgorithms(known: 'rsa-sha2-512');
    expect(a.hostkey.first.name, 'rsa-sha2-512');
    final names = [...a.kex, ...a.hostkey, ...a.cipher, ...a.mac].map((x) => x.name);
    for (final n in names) {
      expect(n, isNot(anyOf(endsWith('sha1'), contains('cbc'), contains('md5'), equals('ssh-rsa'))));
    }
    expect(a.hostkey, hasLength(strongAlgorithms().hostkey.length));
  });

  test('explains an address that cannot be reached', () async {
    final nowhere = DartSshConnector(dial: (_, _, {timeout}) async => throw Exception('no route: secret detail'));
    await expectLater(
      nowhere.readHostKey(target),
      throwsA(isA<SshException>().having((e) => e.message, 'message', isNot(contains('secret')))),
    );
  });
}
