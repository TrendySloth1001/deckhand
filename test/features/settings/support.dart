import 'dart:convert';
import 'dart:io';

import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../tool/mock/mock_coolify.dart';
import '../../support/app.dart';

const shapes = [
  (Size(320, 640), 2.0, Brightness.light),
  (Size(390, 844), 1.0, Brightness.dark),
  (Size(1200, 900), 1.0, Brightness.light),
];

ProviderContainer? _app;

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  _app?.dispose();
  _app = null;
  await tester.pump();
}

/// Closes the app inside the test: some screens refresh themselves, and the framework looks for
/// timers before it runs any clean-up.
void appTest(String name, Future<void> Function(WidgetTester tester) body) => testWidgets(name, (tester) async {
  await body(tester);
  await _close(tester);
});

/// Starts a mock and opens the app on it. Gives back both.
Future<(ProviderContainer, MockCoolify)> start(
  WidgetTester tester,
  String location, {
  (Size, double, Brightness) shape = (const Size(390, 844), 1, Brightness.light),
  String token = MockCoolify.rootToken,
}) async {
  await _close(tester);
  PackageInfo.setMockInitialValues(
    appName: 'Deckhand',
    packageName: 'app.deckhand.example',
    version: '1.2.3',
    buildNumber: '4',
    buildSignature: '',
  );
  final mock = (await tester.runAsync(() => MockCoolify.start(speed: 50)))!;
  addTearDown(() => tester.runAsync(mock.stop));
  final (size, scale, brightness) = shape;
  final app = _app = await openApp(
    tester,
    mock,
    location,
    size: size,
    textScale: scale,
    brightness: brightness,
    token: token,
  );
  return (app, mock);
}

/// Talks to the mock without the app, to see what really changed.
Future<dynamic> call(WidgetTester tester, MockCoolify mock, String path, {String token = MockCoolify.rootToken}) =>
    tester.runAsync(() async {
      final client = HttpClient();
      try {
        final request = await client.getUrl(Uri.parse('${mock.url}/api/v1$path'));
        request.headers.set('authorization', 'Bearer $token');
        final response = await request.close();
        return jsonDecode(await response.transform(utf8.decoder).join());
      } finally {
        client.close(force: true);
      }
    });

/// Catches the addresses that would open in the browser.
List<String> catchLinks(WidgetTester tester) {
  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  final links = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (c) async {
    if (c.method == 'launch') links.add('${(c.arguments as Map)['url']}');
    return true;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  return links;
}

Finder button(String label) => find.widgetWithText(AppButton, label);

Finder inSection(String title, Finder what) => find.descendant(
  of: find.ancestor(of: find.text(title), matching: find.byType(AppSection)).first,
  matching: what,
);

Future<void> tap(WidgetTester tester, Finder finder, {int rounds = 10}) async {
  await tester.ensureVisible(finder.first);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(finder.first);
  await settle(tester, rounds: rounds);
}

Future<void> type(WidgetTester tester, String label, String text) async {
  final field = find.descendant(
    of: find.byWidgetPredicate((w) => w is AppTextField && (w.label == label || w.label == '$label *')),
    matching: find.byType(TextField),
  );
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  await tester.pump();
}

/// Scrolls through the whole page, so that everything on it is drawn once.
Future<void> scrollThrough(WidgetTester tester) async {
  final list = find.byWidgetPredicate((w) => w is ListView && w.scrollDirection == Axis.vertical);
  for (var i = 0; i < 12; i++) {
    await tester.drag(list.first, const Offset(0, -500), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Scrolls down until [finder] is built, because a long page only has what is near the screen.
Future<void> reach(WidgetTester tester, Finder finder) async {
  final page = find.byWidgetPredicate((w) => w is ListView).first;
  for (var i = 0; i < 40 && finder.evaluate().isEmpty; i++) {
    await tester.drag(page, const Offset(0, -200));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> editPart(WidgetTester tester, String title) async {
  await reach(tester, find.text(title));
  await tap(tester, inSection(title, button('Edit')));
}
