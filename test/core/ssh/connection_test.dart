import 'dart:convert';

import 'package:deckhand/core/auth/app_lock.dart';
import 'package:deckhand/core/auth/session.dart';
import 'package:deckhand/core/ssh/phone_key.dart';
import 'package:deckhand/core/ssh/ssh.dart';
import 'package:deckhand/core/ssh/ssh_connector.dart';
import 'package:deckhand/core/ssh/ssh_login.dart';
import 'package:deckhand/core/ssh/ssh_pool.dart';
import 'package:deckhand/core/ssh/ssh_setup.dart';
import 'package:deckhand/core/storage/secure_store.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_ssh.dart';

const server = 'server-one';

Matcher fails(SshErrorKind kind) => throwsA(isA<SshException>().having((e) => e.kind, 'kind', kind));

void main() {
  late FakeSsh ssh;
  late MemorySecureStore store;
  late ProviderContainer app;

  ProviderContainer start() => ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      sshConnectorProvider.overrideWithValue(ssh),
      secureStoreProvider.overrideWithValue(store),
      deviceAuthProvider.overrideWithValue(NoAuth()),
    ],
  );

  String connections(String active) => jsonEncode({
    'activeId': active,
    'connections': [
      for (final id in ['one', 'two']) {'id': id, 'name': id, 'baseUrl': 'https://$id.example.com', 'token': 'x'},
    ],
  });

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    ssh = FakeSsh();
    ssh.answers['/proc/stat'] = SshResult(0, usageOutput(twice: true), '');
    ssh.answers['docker stats'] = const SshResult(0, containerUsageOutput, '');
    store = MemorySecureStore()..values['connections.v1'] = connections('one');
    app = start();
    addTearDown(() => app.dispose());
  });

  SshSetupController setup() => app.read(sshSetupProvider(server).notifier);

  SshLogin login() => app.read(sshLoginProvider(server));

  Future<void> begin() async {
    await app.read(sessionProvider.future);
    await app.read(phoneKeysProvider).loadOrCreate();
  }

  Future<void> setUpSsh() async {
    await begin();
    await setup().saveTarget(host: 'server.example.com', port: 22, user: 'root');
    await setup().trust(await setup().readHostKey());
    await login().check();
  }

  group('the phone key', () {
    test('is made once, kept, and never shown', () async {
      final keys = app.read(phoneKeysProvider);
      expect(await keys.load(), isNull);
      final both = await Future.wait([keys.loadOrCreate(), keys.loadOrCreate()]);
      expect(both[0].publicKey, both[1].publicKey);
      expect((await PhoneKeys(store).loadOrCreate()).publicKey, both[0].publicKey);
      expect(both[0].publicKey, matches(r'^ssh-ed25519 [A-Za-z0-9+/]{68}$'));
      final seed = store.values[PhoneKeys.storageKey]!;
      expect('${both[0]} ${both[0].identity} ${both[0].publicKey}', isNot(contains(seed)));
    });
  });

  group('setup', () {
    test('goes from nothing to ready, and survives a restart', () async {
      await begin();
      expect(await app.read(sshReadyProvider(server).future), isFalse);
      await setUpSsh();
      expect(await app.read(sshReadyProvider(server).future), isTrue);
      app.dispose();
      app = start();
      await begin();
      expect(await app.read(sshReadyProvider(server).future), isTrue);
    });

    test('reading a host key trusts nothing', () async {
      await begin();
      await setup().saveTarget(host: 'server.example.com', port: 22, user: 'root');
      await setup().readHostKey();
      await expectLater(app.read(sshConnectionProvider(server)).open(), fails(SshErrorKind.notSetUp));
      await expectLater(login().check(), fails(SshErrorKind.notSetUp));
      expect(ssh.targets, isEmpty);
    });

    test('a new address must be confirmed again, a new user only checked again', () async {
      await setUpSsh();
      await setup().saveTarget(host: 'server.example.com', port: 22, user: 'deploy');
      var s = (await app.read(sshSetupProvider(server).future))!;
      expect(s.hostKey, firstKey);
      expect(s.ready, isFalse);
      await setup().saveTarget(host: 'other.example.com', port: 22, user: 'deploy');
      s = (await app.read(sshSetupProvider(server).future))!;
      expect(s.hostKey, isNull);
    });

    test('refuses a strange address, port or user', () async {
      await begin();
      for (final (host, port, user) in [
        ('a b', 22, 'root'),
        ('example.com', 0, 'root'),
        ('example.com', 65536, 'root'),
        ('example.com', 22, r'$(reboot)'),
      ]) {
        await expectLater(setup().saveTarget(host: host, port: port, user: user), throwsFormatException);
      }
    });

    test('a changed host key stops everything until the new one is accepted', () async {
      await setUpSsh();
      app.read(sshConnectionProvider(server)).reset();
      ssh.hostKey = otherKey;
      await expectLater(app.read(sshConnectionProvider(server)).open(), fails(SshErrorKind.hostKeyChanged));
      await expectLater(login().check(), fails(SshErrorKind.hostKeyChanged));
      expect((await app.read(sshSetupProvider(server).future))!.hostKey, firstKey);
      await setup().trust(otherKey);
      await login().check();
    });

    test('belongs to one Coolify', () async {
      await setUpSsh();
      await app.read(sessionProvider.notifier).switchTo('two');
      expect(await app.read(sshReadyProvider(server).future), isFalse);
      await expectLater(app.read(sshConnectionProvider(server)).open(), fails(SshErrorKind.notSetUp));
    });

    test('forgetting hangs up', () async {
      await setUpSsh();
      await app.read(sshConnectionProvider(server)).open();
      expect(ssh.open, 1);
      await setup().forget();
      await pumpEventQueue();
      expect(ssh.open, 0);
      expect(store.values.keys, isNot(contains(startsWith('ssh.server'))));
    });

    test('says so when the key could not be removed from the server', () async {
      await setUpSsh();
      ssh.answers['authorized_keys'] = const SshResult(1, '', 'no');
      await expectLater(login().removeKeyFromServer(), fails(SshErrorKind.refused));
    });
  });

  group('the shared connection', () {
    test('is one for everybody, and closes a little after the last one leaves', () async {
      final key = await PhoneKey.fromSeed(List.filled(32, 7));
      final shared = SharedConnection(
        () => ssh.connect(
          const SshTarget(serverUuid: server, host: 'h', port: 22, user: 'root'),
          trusted: firstKey,
          key: key,
        ),
        linger: const Duration(milliseconds: 20),
      );
      final a = shared.open(), b = shared.open();
      final leases = [await a, await b];
      expect(ssh.connections, hasLength(1));
      leases[0].release();
      leases[0].release();
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(ssh.open, 1);
      leases[1].release();
      expect(ssh.open, 1);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(ssh.open, 0);
    });

    test('connects again after it was lost or failed', () async {
      await setUpSsh();
      final shared = app.read(sshConnectionProvider(server));
      final first = await shared.open();
      (first.connection as FakeConnection).close();
      await pumpEventQueue();
      final second = await shared.open();
      expect(second.connection, isNot(first.connection));
      shared.reset();
      await pumpEventQueue();
      ssh.failure = const SshException(SshErrorKind.unreachable, 'gone');
      await expectLater(shared.open(), fails(SshErrorKind.unreachable));
      ssh.failure = null;
      (await shared.open()).release(now: true);
    });
  });

  group('usage', () {
    final seen = <AsyncValue<UsageHistory>>[];
    void watch() {
      seen.clear();
      final sub = app.listen(usageProvider(server), (_, v) => seen.add(v), fireImmediately: true);
      addTearDown(sub.close);
    }

    SshErrorKind? problem() => switch (app.read(usageProvider(server)).error) {
      SshException(:final kind) => kind,
      _ => null,
    };
    int reads() => ssh.commands.where((c) => c.contains('/proc/stat')).length;

    testWidgets('never connects before a host key was confirmed', (tester) async {
      await begin();
      await app.read(appLockProvider.notifier).unlock();
      await setup().saveTarget(host: 'server.example.com', port: 22, user: 'root');
      watch();
      await tester.pump(const Duration(seconds: 30));
      expect(problem(), SshErrorKind.notSetUp);
      expect(ssh.targets, isEmpty);
      expect(ssh.hostKeyReads, 0);
      app.dispose();
    });

    testWidgets('reads every five seconds, and containers less often', (tester) async {
      await setUpSsh();
      await app.read(appLockProvider.notifier).unlock();
      ssh.commands.clear();
      watch();
      await tester.pump();
      await tester.pump();
      final h = app.read(usageProvider(server)).requireValue;
      expect(h.latest!.cpuPercent, closeTo(40, 0.01));
      expect(h.containers, hasLength(2));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(seconds: 5));
      }
      expect(reads(), 5);
      expect(ssh.commands.where((c) => c.contains('docker stats')), hasLength(1));
      expect(ssh.open, 1);
      app.dispose();
      await tester.pump();
      expect(ssh.open, 0);
    });

    testWidgets('waits while locked or in the background', (tester) async {
      await setUpSsh();
      app.read(sshConnectionProvider(server)).reset();
      ssh.commands.clear();
      watch();
      await tester.pump(const Duration(seconds: 20));
      expect(reads(), 0);
      await app.read(appLockProvider.notifier).unlock();
      await tester.pump();
      expect(reads(), 1);
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pump(const Duration(seconds: 50));
      expect(reads(), 1);
      expect(ssh.open, 0);
      for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pump();
      expect(reads(), 2);
      app.read(appLockProvider.notifier).lock();
      await tester.pump(const Duration(seconds: 20));
      expect(reads(), 2);
      expect(ssh.open, 0);
      app.dispose();
    });

    testWidgets('tries again after a lost connection, but not after a changed key', (tester) async {
      await setUpSsh();
      await app.read(appLockProvider.notifier).unlock();
      watch();
      await tester.pump();
      ssh.connections.last.close();
      await tester.pump(const Duration(seconds: 5));
      await tester.pump();
      expect(problem(), SshErrorKind.disconnected);
      await tester.pump(const Duration(seconds: 10));
      await tester.pump();
      expect(problem(), isNull);
      ssh.hostKey = otherKey;
      ssh.connections.last.close();
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 10));
      await tester.pump();
      expect(problem(), SshErrorKind.hostKeyChanged);
      final tries = ssh.targets.length;
      await tester.pump(const Duration(minutes: 5));
      expect(ssh.targets, hasLength(tries));
      app.dispose();
    });
  });
}
