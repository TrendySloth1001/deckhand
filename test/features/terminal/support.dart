import 'package:deckhand/app.dart';
import 'package:deckhand/core/auth/app_lock.dart';
import 'package:deckhand/core/router.dart';
import 'package:deckhand/features/servers/data/location.dart';
import 'package:deckhand/core/ssh/phone_key.dart';
import 'package:deckhand/core/ssh/ssh.dart';
import 'package:deckhand/core/ssh/ssh_connector.dart';
import 'package:deckhand/core/ssh/ssh_login.dart';
import 'package:deckhand/core/ssh/ssh_setup.dart';
import 'package:deckhand/core/storage/prefs.dart';
import 'package:deckhand/core/storage/secure_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/mock/mock_coolify.dart';
import '../../core/ssh/fake_ssh.dart';
import '../../support/app.dart';

export 'package:flutter_test/flutter_test.dart';

export '../../../tool/mock/mock_coolify.dart';
export '../../core/ssh/fake_ssh.dart';
export '../../support/app.dart';

final mainServer = 'servermain'.padRight(24, '0');
final edgeServer = 'serveredge'.padRight(24, '0');

/// Says no when asked, like a wrong finger.
class Gate implements DeviceAuth {
  bool yes = true;
  final asked = <String>[];
  @override
  Future<bool> available() async => true;
  @override
  Future<bool> confirm(String reason) async {
    asked.add(reason);
    return yes;
  }
}

/// The real one doesn't ask again for two minutes, which would hide a missing question.
class AlwaysAsks extends AppLock {
  @override
  Future<bool> confirm(String reason) => ref.read(deviceAuthProvider).confirm(reason);
}

class Bench {
  Bench(this.tester, this.app, this.ssh, this.gate);
  final WidgetTester tester;
  final ProviderContainer app;
  final FakeSsh ssh;
  final Gate gate;
  String clipboard = '';

  Future<void> go(String location) async {
    app.read(routerProvider).go(location);
    await settle(tester);
  }

  Future<void> tap(Object what) async {
    final f = what is Finder ? what : find.text(what as String);
    // What is far down in a list isn't built yet.
    for (var i = 0; i < 20 && f.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -250));
      await tester.pump();
    }
    await tester.ensureVisible(f.last);
    await tester.pump();
    await tester.tap(f.last);
    await settle(tester, rounds: 6);
  }

  /// As if the person had set SSH up earlier.
  Future<void> setUp(String server) async {
    final s = app.read(sshSetupProvider(server).notifier);
    await app.read(phoneKeysProvider).loadOrCreate();
    await s.saveTarget(host: 'server.example.com', port: 22, user: 'root');
    await s.trust(ssh.hostKey);
    await app.read(sshLoginProvider(server)).check();
  }

  Future<SshSetup?> setup(String server) => app.read(sshSetupProvider(server).future);
}

/// The hosts whose location was looked up.
final placesAsked = <String>[];

/// The whole app with a pretend Coolify and a pretend SSH server.
void terminalTest(
  String name,
  Future<void> Function(Bench b) body, {
  Size size = const Size(390, 844),
  double textScale = 1,
  Brightness brightness = Brightness.light,
  List<Override> overrides = const [],
}) => testWidgets(name, (tester) async {
  final mock = (await tester.runAsync(() => MockCoolify.start(speed: 50)))!;
  addTearDown(() => tester.runAsync(mock.stop));
  final first = await openApp(tester, mock, Routes.home, size: size, textScale: textScale, brightness: brightness);
  final ssh = FakeSsh()
    ..answers['docker ps'] = const SshResult(0, containersOutput, '')
    ..answers['docker stats'] = const SshResult(0, containerUsageOutput, '')
    ..answers['/proc/stat'] = SshResult(0, usageOutput(twice: true), '');
  final gate = Gate();
  placesAsked.clear();
  final app = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      prefsProvider.overrideWithValue(first.read(prefsProvider)),
      secureStoreProvider.overrideWithValue(first.read(secureStoreProvider)),
      deviceAuthProvider.overrideWithValue(gate),
      appLockProvider.overrideWith(AlwaysAsks.new),
      ...overrides,
      sshConnectorProvider.overrideWithValue(ssh),
      askPlaceProvider.overrideWithValue((host) async {
        placesAsked.add(host);
        return const Place(city: 'Town', country: 'Land', company: 'Example Net');
      }),
    ],
  );
  final b = Bench(tester, app, ssh, gate);
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') b.clipboard = (call.arguments as Map)['text'] as String;
    return call.method == 'Clipboard.getData' ? {'text': b.clipboard} : null;
  });
  await tester.pumpWidget(UncontrolledProviderScope(key: UniqueKey(), container: app, child: const DeckhandApp()));
  first.dispose();
  await settle(tester);
  try {
    await body(b);
  } finally {
    await tester.pumpWidget(const SizedBox());
    app.dispose();
    await tester.pump(const Duration(seconds: 10));
  }
});
