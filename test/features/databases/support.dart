import 'dart:convert';
import 'dart:io';

import 'package:deckhand/core/auth/app_lock.dart';
import 'package:deckhand/core/storage/prefs.dart';
import 'package:deckhand/core/storage/secure_store.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/mock/mock_coolify.dart';
import '../../support/app.dart';

ProviderContainer? _app;

/// Opens the app, closing the one this test had open before.
Future<ProviderContainer> open(
  WidgetTester tester,
  MockCoolify mock,
  String location, {
  (Size, double, Brightness) shape = (const Size(390, 844), 1, Brightness.light),
  String token = MockCoolify.rootToken,
}) async {
  await _close(tester);
  final (size, scale, brightness) = shape;
  return _app = await openApp(
    tester,
    mock,
    location,
    size: size,
    textScale: scale,
    brightness: brightness,
    token: token,
  );
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  _app?.dispose();
  _app = null;
  await tester.pump();
}

/// These screens refresh themselves, and the clean-up in openApp runs after the framework has
/// already looked for timers. So the app is closed inside the test.
void appTest(String name, Future<void> Function(WidgetTester tester) body) => testWidgets(name, (tester) async {
  await body(tester);
  await _close(tester);
});

String uid(String name) => name.padRight(24, '0');

Future<MockCoolify> startMock(WidgetTester tester) async {
  final mock = (await tester.runAsync(() => MockCoolify.start(speed: 50)))!;
  addTearDown(() => tester.runAsync(mock.stop));
  return mock;
}

/// Talks to the mock without the app, to see what really changed.
Future<dynamic> call(WidgetTester tester, MockCoolify mock, String path, {String method = 'GET', Object? body}) async =>
    tester.runAsync(() async {
      final client = HttpClient();
      try {
        final request = await client.openUrl(method, Uri.parse('${mock.url}/api/v1$path'));
        request.headers.set('authorization', 'Bearer ${MockCoolify.rootToken}');
        if (body != null) {
          request.headers.contentType = ContentType.json;
          request.write(jsonEncode(body));
        }
        final response = await request.close();
        return jsonDecode(await response.transform(utf8.decoder).join());
      } finally {
        client.close(force: true);
      }
    });

Finder button(String label) => find.widgetWithText(AppButton, label);

/// The Edit button in the heading of one section.
Finder editOf(String section) => find.descendant(
  of: find.ancestor(of: find.text(section), matching: find.byType(AppSection)).first,
  matching: button('Edit'),
);

Future<void> tap(WidgetTester tester, Finder finder, {int rounds = 10}) async {
  await tester.ensureVisible(finder.first);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(finder.first);
  await settle(tester, rounds: rounds);
}

Future<void> openTab(WidgetTester tester, String label) =>
    tap(tester, find.descendant(of: find.byType(AppTabs), matching: find.text(label)));

Finder field(String label) => find.descendant(
  of: find.byWidgetPredicate((w) => w is AppTextField && (w.label == label || w.label == '$label *')),
  matching: find.byType(TextField),
);

Future<void> type(WidgetTester tester, String label, String text) async {
  await tester.ensureVisible(field(label));
  await tester.enterText(field(label), text);
  await tester.pump();
}

/// Fills in the name that a dangerous action asks for.
Future<void> typeName(WidgetTester tester, String name) async {
  await tester.enterText(find.byType(TextField).last, name);
  await tester.pump();
}

/// Scrolls through the whole page, so that everything on it is drawn once.
Future<void> scrollThrough(WidgetTester tester) async {
  final list = find.byWidgetPredicate((w) => w is ListView && w.scrollDirection == Axis.vertical);
  if (list.evaluate().isEmpty) return;
  for (var i = 0; i < 12; i++) {
    await tester.drag(list.first, const Offset(0, -500), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 100));
  }
}

const shapes = [
  (Size(320, 640), 2.0, Brightness.light),
  (Size(390, 844), 1.0, Brightness.dark),
  (Size(1200, 900), 1.0, Brightness.light),
];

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
