import 'package:deckhand/app.dart';
import 'package:deckhand/core/auth/app_lock.dart';
import 'package:deckhand/core/auth/session.dart';
import 'package:deckhand/core/router.dart';
import 'package:deckhand/core/storage/prefs.dart';
import 'package:deckhand/core/storage/secure_store.dart';
import 'package:deckhand/features/connect/sign_in_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/mock/mock_coolify.dart';
import '../../core/auth/session_test.dart' show ShakyStore;
import '../../support/app.dart';
import 'support.dart';

void main() {
  Future<void> fill(WidgetTester tester, Phone phone, String token) async {
    await type(tester, 'Address', phone.mock.url);
    await type(tester, 'API token', token);
    await tap(tester, button('Connect'), rounds: 16);
  }

  phoneTest('signs in, keeps the token in secure storage, and opens home', (tester, phone) async {
    await signOutOfAll(tester, phone);
    expect(find.byType(SignInScreen), findsOneWidget);
    final calls = catchCalls(tester, 'flutter/platform');
    await fill(tester, phone, ' ${MockCoolify.rootToken}\n');
    expect(find.byType(SignInScreen), findsNothing);
    final c = phone.session.active!;
    expect((c.baseUrl, c.token), (phone.mock.url, MockCoolify.rootToken));
    expect((c.teamName, c.version), ('Example Team', '4.1.2'));
    expect(phone.stored, contains(MockCoolify.rootToken));
    expect(phone.owner.asked, ['Unlock Deckhand']);
    // The token doesn't stay on the clipboard.
    expect(calls.where((c) => c.method == 'Clipboard.setData').single.arguments, {'text': ''});
  });

  phoneTest('a wrong token is explained, and nothing is kept', (tester, phone) async {
    await signOutOfAll(tester, phone);
    await fill(tester, phone, '9|wrong-token');
    expect(find.textContaining("didn't accept this token"), findsOneWidget);
    expect(spoken(tester), isNot(contains('wrong-token')));
    expect(phone.session.connections, isEmpty);
    expect(phone.stored, isNot(contains('wrong-token')));
    await fill(tester, phone, MockCoolify.rootToken);
    expect(find.byType(SignInScreen), findsNothing);
  });

  phoneTest('missing details and a bad address are marked, without a request', (tester, phone) async {
    await signOutOfAll(tester, phone);
    await tap(tester, button('Connect'));
    expect(find.text('Enter the address of your Coolify.'), findsOneWidget);
    expect(find.text('Paste your API token.'), findsOneWidget);
    await type(tester, 'Address', 'https://user:pass@example.com');
    await type(tester, 'API token', '1|x');
    await tap(tester, button('Connect'));
    expect(find.text("That doesn't look like a web address."), findsOneWidget);
    expect(phone.owner.asked, isEmpty);
  });

  phoneTest('storage that fails is said, and the connections come back with Try again', (tester, phone) async {
    final store = ShakyStore()
      ..values.addAll((phone.app.read(secureStoreProvider) as MemorySecureStore).values)
      ..broken = true;
    final app = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        prefsProvider.overrideWithValue(phone.app.read(prefsProvider)),
        secureStoreProvider.overrideWithValue(store),
        deviceAuthProvider.overrideWithValue(phone.owner),
      ],
    );
    addTearDown(app.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(key: UniqueKey(), container: app, child: const DeckhandApp()));
    await settle(tester);
    expect(find.text('Could not read the saved connections'), findsOneWidget);
    expect(find.text('API token'), findsNothing);
    await tap(tester, button('Start again'));
    await tap(tester, button('Cancel'));
    expect(store.values, contains('connections.v1'));
    store.broken = false;
    await tap(tester, button('Try again'));
    expect(find.byType(SignInScreen), findsNothing);
    expect(app.read(sessionProvider).requireValue.active!.id, 'test');
    await tester.pumpWidget(const SizedBox());
    app.dispose();
  });

  phoneTest('a server that is away is explained', (tester, phone) async {
    await signOutOfAll(tester, phone);
    await tester.runAsync(phone.mock.stop);
    await fill(tester, phone, MockCoolify.rootToken);
    expect(find.textContaining("Can't reach the server"), findsOneWidget);
    expect(phone.session.connections, isEmpty);
  });

  phoneTest('needs a phone with a screen lock, and its owner', (tester, phone) async {
    await signOutOfAll(tester, phone);
    phone.owner.hasLock = false;
    await fill(tester, phone, MockCoolify.rootToken);
    expect(find.textContaining('Set up a screen lock'), findsOneWidget);
    phone.owner
      ..hasLock = true
      ..accepts = false;
    await tap(tester, button('Connect'));
    expect(phone.session.connections, isEmpty);
    expect(phone.stored, isNot(contains(MockCoolify.rootToken)));
  });

  phoneTest('the token is never readable on the screen', (tester, phone) async {
    await signOutOfAll(tester, phone);
    await type(tester, 'API token', MockCoolify.rootToken);
    final field = tester.widget<TextField>(
      find.byWidgetPredicate((w) => w is TextField && w.controller?.text == MockCoolify.rootToken),
    );
    expect((field.obscureText, field.autocorrect, field.enableSuggestions), (true, false, false));
    expect(spoken(tester), isNot(contains('mock-root')));
  });

  phoneTest('opens the token page of the typed address', (tester, phone) async {
    await signOutOfAll(tester, phone);
    final calls = catchCalls(tester, 'plugins.flutter.io/url_launcher', answer: true);
    await tap(tester, button('How to get a token'));
    await tap(tester, button('Open API tokens'));
    expect(calls, isEmpty);
    await type(tester, 'Address', 'https://coolify.example.com/login');
    await tap(tester, button('How to get a token'));
    await tap(tester, button('Open API tokens'));
    final launch = calls.firstWhere((c) => c.method == 'launch');
    expect((launch.arguments as Map)['url'], 'https://coolify.example.com/security/api-tokens');
  });

  for (final shape in const [
    (Size(320, 640), 2.0, Brightness.light),
    (Size(390, 844), 1.0, Brightness.dark),
    (Size(1200, 900), 1.0, Brightness.light),
  ]) {
    phoneTest(
      'draws at ${shape.$1.width.round()} wide, signed in and out',
      shape: shape,
      location: Routes.addConnection,
      (tester, phone) async {
        expect(find.text('Add a Coolify'), findsOneWidget);
        await signOutOfAll(tester, phone);
        expect(find.text('Welcome to Deckhand'), findsOneWidget);
        for (var i = 0; i < 6; i++) {
          await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -400), warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(tester.takeException(), isNull);
      },
    );
  }
}
