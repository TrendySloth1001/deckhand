import 'dart:convert';
import 'dart:io';

import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/mock/mock_coolify.dart';
import '../../support/app.dart';

/// A test that closes the app at the end of its body. The framework looks for running timers before
/// the clean-up in openApp, and idle connections have one of 20 seconds.
void appTest(String name, Future<void> Function(WidgetTester tester) body) => testWidgets(name, (tester) async {
  await body(tester);
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 25));
});

Future<MockCoolify> startMock(WidgetTester tester, {double speed = 50}) async {
  // openApp does this too, but some tests ask the mock before that.
  HttpOverrides.global = null;
  final mock = (await tester.runAsync(() => MockCoolify.start(speed: speed)))!;
  addTearDown(() => tester.runAsync(mock.stop));
  return mock;
}

/// Asks the mock directly, to check what the app changed or to change something behind its back.
Future<dynamic> ask(WidgetTester tester, MockCoolify mock, String path, {String method = 'GET', Object? body}) async =>
    tester.runAsync(() async {
      final client = HttpClient();
      try {
        final r = await client.openUrl(method, Uri.parse('${mock.url}/api/v1$path'));
        r.headers
          ..set('authorization', 'Bearer ${MockCoolify.rootToken}')
          ..set('accept', 'application/json')
          ..contentType = ContentType.json;
        if (body != null) r.write(jsonEncode(body));
        return jsonDecode(await utf8.decodeStream(await r.close()));
      } finally {
        client.close(force: true);
      }
    });

Future<void> tapAndSettle(WidgetTester tester, Finder finder, {int rounds = 8}) async {
  await tester.ensureVisible(finder);
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(finder);
  await settle(tester, rounds: rounds);
}

/// Picks [option] in the field labelled [label].
Future<void> choose(WidgetTester tester, String label, String option) async {
  final field = find.byWidgetPredicate((w) => w is AppSelect && (w.label == label || w.label == '$label *'));
  await tapAndSettle(tester, find.descendant(of: field, matching: find.byType(InkWell)).last);
  await tapAndSettle(tester, find.text(option).last);
}

String id(String name) => name.padRight(24, '0');
