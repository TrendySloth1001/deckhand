import 'dart:convert';
import 'dart:io';

import 'package:deckhand/app.dart';
import 'package:deckhand/core/auth/app_lock.dart';
import 'package:deckhand/core/router.dart';
import 'package:deckhand/core/storage/prefs.dart';
import 'package:deckhand/core/storage/secure_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../tool/mock/mock_coolify.dart';

/// A test that opens the app. It closes the app at the end of its body, because the framework
/// looks for running timers before any addTearDown, and idle connections have one.
void testApp(String name, Future<void> Function(WidgetTester tester) body) => testWidgets(name, (tester) async {
  await body(tester);
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 25));
});

/// Starts the whole app against [mock], signed in and unlocked, at [location].
/// Any overflow or exception while drawing fails the test.
///
/// ```dart
/// testApp('shows servers', (tester) async {
///   final mock = (await tester.runAsync(() => MockCoolify.start(speed: 50)))!;
///   addTearDown(() => tester.runAsync(mock.stop));
///   await openApp(tester, mock, Routes.servers);
///   expect(find.text('…'), findsOneWidget);
/// });
/// ```
Future<ProviderContainer> openApp(
  WidgetTester tester,
  MockCoolify mock,
  String location, {
  Size size = const Size(390, 844),
  double textScale = 1,
  Brightness brightness = Brightness.light,
  String token = MockCoolify.rootToken,
}) async {
  HttpOverrides.global = null;
  await _loadFonts();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final store = MemorySecureStore()
    ..values['connections.v1'] = jsonEncode({
      'activeId': 'test',
      'connections': [
        {'id': 'test', 'name': 'Test Coolify', 'baseUrl': mock.url, 'token': token, 'teamName': 'Example Team', 'version': '4.7.0'},
      ],
    });
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      secureStoreProvider.overrideWithValue(store),
      deviceAuthProvider.overrideWithValue(NoAuth()),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const DeckhandApp()));
  await settle(tester);
  container.read(routerProvider).go(location);
  await settle(tester);
  // Cancels timers before the test framework checks for them.
  addTearDown(() => tester.pumpWidget(const SizedBox()));
  return container;
}

/// Lets real requests finish and redraws. Use it instead of pumpAndSettle, which can't wait for the network.
Future<void> settle(WidgetTester tester, {int rounds = 12}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
    await tester.pump(const Duration(milliseconds: 60));
  }
}

bool _fonts = false;
Future<void> _loadFonts() async {
  if (_fonts) return;
  _fonts = true;
  for (final (family, files) in const [
    ('Geist', ['Geist-400', 'Geist-500', 'Geist-600']),
    ('GeistMono', ['GeistMono-400', 'GeistMono-600']),
  ]) {
    final l = FontLoader(family);
    for (final f in files) {
      l.addFont(rootBundle.load('assets/fonts/$f.ttf'));
    }
    await l.load();
  }
}
