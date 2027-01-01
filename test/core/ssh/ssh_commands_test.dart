import 'dart:io';

import 'package:deckhand/core/ssh/phone_key.dart';
import 'package:deckhand/core/ssh/ssh_commands.dart';
import 'package:flutter_test/flutter_test.dart';

const hostile = [
  '',
  ' ',
  '-it',
  '--privileged',
  '.hidden',
  'a b',
  'a;reboot',
  'a&&reboot',
  'a|sh',
  r'a$(reboot)',
  'a`reboot`',
  "a'; reboot; '",
  'a"b',
  'a\nreboot',
  'a\n',
  'a\r',
  'a\x00b',
  'a\x1b[2J',
  'a/../b',
  r'a\b',
  'a>b',
  'a*',
  '~root',
  'café',
  'a\u202Eb',
];

void main() {
  test('takes the names Docker allows and nothing else', () {
    for (final ok in ['a', 'coolify-proxy', 'app_1.web', '0abc', 'X' * 200]) {
      expect(isContainerName(ok), isTrue, reason: ok);
      expect(containerShellCommand(ok), contains(ok));
    }
    for (final bad in [...hostile, 'x' * 201]) {
      expect(isContainerName(bad), isFalse, reason: bad);
      expect(() => containerShellCommand(bad), throwsFormatException, reason: bad);
    }
  });

  test('checks hosts and user names', () {
    for (final ok in ['example.com', '192.0.2.10', 'my-server', '2001:db8::1', '::1']) {
      expect(isHost(ok), isTrue, reason: ok);
    }
    for (final bad in [
      ...hostile,
      'ssh://example.com',
      'example.com:22',
      'user@example.com',
      'a..b',
      ':::',
      '-a.com',
    ]) {
      expect(isHost(bad), isFalse, reason: bad);
    }
    expect(isUserName('root') && isUserName('deploy-1') && isUserName('_svc'), isTrue);
    for (final bad in [...hostile, 'x' * 33, 'root@host']) {
      expect(isUserName(bad), isFalse, reason: bad);
    }
  });

  test('a quoted word reaches the shell exactly as it was', () async {
    for (final word in hostile.where((w) => !w.contains('\x00'))) {
      final r = await Process.run('sh', ['-c', 'printf %s ${shellQuote(word)}']);
      expect(r.stdout, word);
    }
  });

  test('every command is valid shell', () async {
    final key = (await PhoneKey.fromSeed(List.filled(32, 7))).publicKey;
    for (final c in [
      containerShellCommand('web-1'),
      listContainersCommand,
      containerUsageCommand,
      serverUsageCommand(twice: true),
      serverUsageCommand(twice: false),
      allowKeyCommand(key),
      removeKeyCommand(key),
    ]) {
      // -n reads without running.
      expect((await Process.run('sh', ['-n', '-c', c])).exitCode, 0, reason: c);
    }
  });

  group('authorized_keys', () {
    late Directory home;
    late String key;
    setUp(() async {
      home = await Directory.systemTemp.createTemp('deckhand-home');
      key = (await PhoneKey.fromSeed(List.filled(32, 7))).publicKey;
    });
    tearDown(() => home.delete(recursive: true));

    File file() => File('${home.path}/.ssh/authorized_keys');
    Future<void> run(String command) async {
      // A made-up home, so the real one is never touched.
      final r = await Process.run(
        '/bin/sh',
        ['-c', command],
        environment: {'HOME': home.path, 'PATH': '/usr/bin:/bin'},
        includeParentEnvironment: false,
      );
      expect(r.exitCode, 0, reason: '${r.stderr}');
    }

    List<String> lines() => [
      for (final l in file().readAsLinesSync())
        if (l.isNotEmpty) l,
    ];

    test('is made with safe permissions, and adding twice adds once', () async {
      await run(allowKeyCommand(key));
      await run(allowKeyCommand(key));
      expect(lines(), ['restrict,pty $key deckhand']);
      expect(file().statSync().modeString(), 'rw-------');
      expect(file().parent.statSync().modeString(), 'rwx------');
    });

    test('keeps other keys when adding and removing, even without a line break at the end', () async {
      file().parent.createSync();
      file().writeAsStringSync('ssh-ed25519 OTHERONE someone\nssh-ed25519 OTHERTWO else');
      await run(allowKeyCommand(key));
      expect(lines(), ['ssh-ed25519 OTHERONE someone', 'ssh-ed25519 OTHERTWO else', 'restrict,pty $key deckhand']);
      await run(removeKeyCommand(key));
      await run(removeKeyCommand(key));
      expect(lines(), ['ssh-ed25519 OTHERONE someone', 'ssh-ed25519 OTHERTWO else']);
    });

    test('removing works for the only key, and when there is no file', () async {
      await run(removeKeyCommand(key));
      await run(allowKeyCommand(key));
      await run(removeKeyCommand(key));
      expect(lines(), isEmpty);
    });

    test('a key that is not a key never gets into a command', () {
      for (final bad in ['', "$key'; reboot; '", '$key\n', 'ssh-rsa AAAA', 'ssh-ed25519 AAAA"']) {
        expect(() => allowKeyCommand(bad), throwsFormatException);
        expect(() => removeKeyCommand(bad), throwsFormatException);
      }
    });
  });
}
