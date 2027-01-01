import 'dart:convert';
import 'dart:io';

import 'package:deckhand/core/api/api_client.dart';
import 'package:deckhand/core/auth/session.dart';
import 'package:deckhand/core/ssh/old_keys.dart';
import 'package:deckhand/core/ssh/phone_key.dart';
import 'package:deckhand/core/ssh/ssh.dart';
import 'package:deckhand/core/ssh/ssh_connector.dart';
import 'package:deckhand/core/ssh/ssh_setup.dart';
import 'package:deckhand/core/storage/prefs.dart';
import 'package:deckhand/core/storage/secure_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Storage that fails as long as it is told to, as a phone's sometimes does.
class ShakyStore extends MemorySecureStore {
  bool broken = false;
  @override
  Future<String?> read(String key) async => broken ? throw StateError('keystore') : super.read(key);
}

void main() {
  late ShakyStore store;
  late ProviderContainer app;
  late String url;
  SessionController controller() => app.read(sessionProvider.notifier);
  Session session() => app.read(sessionProvider).requireValue;
  List<String> saved() => [
    for (final c in (jsonDecode(store.values['connections.v1']!) as Map)['connections'] as List) c['token'] as String,
  ];

  /// One Coolify where the token says which team it belongs to: the number before the bar.
  setUp(() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    url = 'http://127.0.0.1:${server.port}';
    server.listen((r) {
      final team = r.headers.value('authorization')!.split(' ').last.split('|').first;
      r.response.headers.contentType = ContentType.json;
      r.response.write(
        r.uri.path.endsWith('/version')
            ? '"4.1.2"'
            : jsonEncode({'id': int.parse(team), 'name': team == '9' ? 'Other' : 'Web'}),
      );
      r.response.close();
    });
    store = ShakyStore();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    app = ProviderContainer(
      retry: (_, _) => null,
      overrides: [secureStoreProvider.overrideWithValue(store), prefsProvider.overrideWithValue(prefs)],
    );
    addTearDown(app.dispose);
  });

  void keep(List<String> ids, {required String active, String? team}) => store.values['connections.v1'] = jsonEncode({
    'activeId': active,
    'connections': [
      for (final id in ids) {'id': id, 'name': id, 'baseUrl': url, 'token': 'token-$id', 'teamName': team},
    ],
  });

  test('two teams with the same name are two connections', () async {
    await app.read(sessionProvider.future);
    await controller().signIn(address: url, token: '1|a', name: 'Production');
    await controller().signIn(address: url, token: '2|b');
    expect(saved(), ['1|a', '2|b']);
    expect(session().connections.first.name, 'Production');
    // The same team again only gets the new token.
    await controller().signIn(address: url, token: '1|c');
    expect(saved(), ['2|b', '1|c']);
    expect(session().active!.name, 'Production');
  });

  test('a token is not replaced by one of another team', () async {
    await app.read(sessionProvider.future);
    await controller().signIn(address: url, token: '1|a');
    final id = session().active!.id;
    await expectLater(
      controller().replaceToken(id, '2|b'),
      throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('another team'))),
    );
    expect(saved(), ['1|a']);
    await controller().replaceToken(id, '1|b');
    expect(saved(), ['1|b']);
  });

  test('a connection saved without a team id is known by its name, and gets the id', () async {
    keep(['old'], active: 'old', team: 'Web');
    await app.read(sessionProvider.future);
    await expectLater(controller().replaceToken('old', '9|x'), throwsA(isA<ApiException>()));
    await controller().signIn(address: url, token: '1|a');
    expect(session().active!.id, 'old');
    expect(session().active!.teamId, 1);
  });

  test('signing out of another connection leaves the one in use', () async {
    keep(['a', 'b', 'c'], active: 'c');
    await app.read(sessionProvider.future);
    await controller().signOut('b');
    expect(session().active!.id, 'c');
    await controller().signOut('c');
    expect(session().active!.id, 'a');
  });

  test('storage that fails once does not cost the saved connections', () async {
    keep(['a', 'b'], active: 'b', team: 'Other');
    store.broken = true;
    await expectLater(app.read(sessionProvider.future), throwsStateError);
    await expectLater(
      controller().signIn(address: url, token: '1|new'),
      throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('nothing was changed'))),
    );
    expect(saved(), ['token-a', 'token-b']);
    store.broken = false;
    await controller().signIn(address: url, token: '1|new');
    expect(saved(), ['token-a', 'token-b', '1|new']);
  });

  group('the SSH key', () {
    late String publicKey;
    setUp(() async {
      keep(['a', 'b'], active: 'a');
      SshSetup setup(String host, {int port = 22}) => SshSetup(
        target: SshTarget(serverUuid: 'server', host: host, port: port, user: 'root'),
        hostKey: const HostKey(type: 'ssh-ed25519', fingerprint: 'SHA256:x'),
        worked: true,
      );
      store.values['ssh.server.v1.a.server'] = setup('one.example.com').encode();
      store.values['ssh.server.v1.b.server'] = setup('two.example.com', port: 2222).encode();
      await app.read(sessionProvider.future);
      publicKey = (await app.read(phoneKeysProvider).loadOrCreate()).publicKey;
    });
    Future<Map<String, List<String>>> old() async => {
      for (final k in await app.read(oldKeysProvider.future)) k.publicKey: k.places,
    };

    test('goes with the last connection, and where it has to be removed is kept', () async {
      expect(await app.read(oldKeysProvider.notifier).placesOf('b'), ['root@two.example.com, port 2222']);
      await controller().signOut('a');
      expect((await app.read(phoneKeysProvider).load())?.publicKey, publicKey);
      expect(await old(), {
        publicKey: ['root@one.example.com'],
      });
      await controller().signOut('b');
      expect(await app.read(phoneKeysProvider).load(), isNull);
      expect(store.values.keys.where((k) => k.startsWith('ssh.')), [OldKeys.storageKey]);

      // Still there after a restart, until the person says it is done.
      app.invalidate(oldKeysProvider);
      expect(await old(), {
        publicKey: ['root@one.example.com', 'root@two.example.com, port 2222'],
      });
      await app.read(oldKeysProvider.notifier).clear();
      expect(await old(), isEmpty);
    });

    test('can be replaced, and then has to be allowed again everywhere', () async {
      expect((await app.read(sshSetupProvider('server').future))!.ready, true);
      await app.read(oldKeysProvider.notifier).replace();
      final next = (await app.read(phoneKeysProvider).load())!.publicKey;
      expect(next, isNot(publicKey));
      expect((await old())[publicKey], hasLength(2));
      final setup = (await app.read(sshSetupProvider('server').future))!;
      expect((setup.ready, setup.hostKey?.fingerprint), (false, 'SHA256:x'));
    });
  });
}
