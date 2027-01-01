import 'package:deckhand/core/auth/app_lock.dart';
import 'package:deckhand/core/storage/prefs.dart';
import 'package:deckhand/core/storage/secure_store.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/mock/mock_coolify.dart';
import '../../mock/client.dart';
import '../../support/app.dart';

String id(String name) => name.padRight(24, '0');

final wiki = id('servicewiki'), queue = id('servicequeue'), registry = id('serviceregistry');
final web = '/services/$wiki/applications/${id('subwikiweb')}';
final postgres = '/services/$wiki/databases/${id('subwikipostgres')}';
final redis = '/services/$wiki/databases/${id('subwikiredis')}';

final _open = <ProviderContainer>[];

/// A widget test that closes the app at its end, before the framework looks for timers that still run.
void appTest(String name, Future<void> Function(WidgetTester tester) body) => testWidgets(name, (tester) async {
  _open.clear();
  await body(tester);
  await closeApp(tester);
});

Future<ProviderContainer> open(
  WidgetTester tester,
  MockCoolify mock,
  String location, {
  Size size = const Size(390, 844),
  double textScale = 1,
  Brightness brightness = Brightness.light,
  String token = MockCoolify.rootToken,
}) async {
  await closeApp(tester);
  final container = await openApp(
    tester,
    mock,
    location,
    size: size,
    textScale: textScale,
    brightness: brightness,
    token: token,
  );
  _open.add(container);
  return container;
}

Future<void> closeApp(WidgetTester tester) async {
  if (_open.isEmpty) return;
  await tester.pumpWidget(const SizedBox());
  for (final c in _open) {
    c.dispose();
  }
  _open.clear();
  await settle(tester, rounds: 2);
}

Future<MockCoolify> startMock(WidgetTester tester) async {
  final mock = (await tester.runAsync(() => MockCoolify.start(speed: 50)))!;
  addTearDown(() => tester.runAsync(mock.stop));
  return mock;
}

/// What the server has now.
Future<Map<String, Object?>> read(WidgetTester tester, MockCoolify mock, String path) async =>
    (await tester.runAsync(() => Client(mock).get(path)))!.body! as Map<String, Object?>;

/// Presses the button with this label on the top-most sheet or page.
Future<void> press(WidgetTester tester, String label) async {
  final button = find.widgetWithText(AppButton, label).last;
  await tester.ensureVisible(button);
  await tester.pump();
  await tester.tap(button);
  await settle(tester);
}

Future<void> pressText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pump();
  await tester.tap(find.text(text).last);
  await settle(tester);
}

/// Opens the Edit form of one section.
Future<void> edit(WidgetTester tester, String section) async {
  final button = find.descendant(
    of: find.widgetWithText(AppSection, section),
    matching: find.widgetWithText(AppButton, 'Edit'),
  );
  await tester.ensureVisible(button);
  await tester.pump();
  await tester.tap(button);
  await settle(tester);
}

Future<void> fill(WidgetTester tester, String label, String text) async {
  final field = find.descendant(of: find.widgetWithText(AppTextField, label), matching: find.byType(TextField));
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  await tester.pump();
}

/// The phone's lock in a test: counts how often it was asked, and can say no.
class FakeAuth implements DeviceAuth {
  int asked = 0;
  bool allow = true;

  @override
  Future<bool> available() async => true;
  @override
  Future<bool> confirm(String reason) async {
    asked++;
    return allow;
  }
}

/// Puts a [FakeAuth] in the open app.
FakeAuth watchLock(ProviderContainer app) {
  final auth = FakeAuth();
  app.updateOverrides([
    prefsProvider.overrideWithValue(app.read(prefsProvider)),
    secureStoreProvider.overrideWithValue(app.read(secureStoreProvider)),
    deviceAuthProvider.overrideWithValue(auth),
  ]);
  return auth;
}
