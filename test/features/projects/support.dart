import 'package:deckhand/core/api/api_client.dart';
import 'package:deckhand/core/api/json.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/mock/mock_coolify.dart';
import '../../support/app.dart';

String uid(String name) => name.padRight(24, '0');

final shop = uid('projectshop'), empty = uid('projectempty'), long = uid('projectlong');
final shopProduction = uid('envshopproduction'), emptyProduction = uid('envemptyproduction');
final reportsProduction = uid('envreportsproduction');

final _open = <ProviderContainer>[];

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  for (final c in _open) {
    c.dispose();
  }
  _open.clear();
  await tester.pump();
}

/// A widget test that closes the app at its end: the framework looks for running timers,
/// such as the one that refreshes statuses, before the tear-downs of [openApp] stop them.
void screenTest(String description, Future<void> Function(WidgetTester tester) body) =>
    testWidgets(description, (tester) async {
      await body(tester);
      await _close(tester);
    });

/// [openApp], which can be called again in the same test.
Future<ProviderContainer> openScreen(
  WidgetTester tester,
  MockCoolify mock,
  String location, {
  Size size = const Size(390, 844),
  double textScale = 1,
  Brightness brightness = Brightness.light,
  String token = MockCoolify.rootToken,
}) async {
  await _close(tester);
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

Future<MockCoolify> startMock(WidgetTester tester) async {
  final mock = (await tester.runAsync(() => MockCoolify.start(speed: 50)))!;
  addTearDown(() => tester.runAsync(mock.stop));
  return mock;
}

/// Asks the mock directly, past the app.
Future<T> ask<T>(WidgetTester tester, MockCoolify mock, Future<T> Function(ApiClient api) question) async {
  final api = ApiClient(baseUrl: mock.url, token: MockCoolify.rootToken);
  final answer = await tester.runAsync(() => question(api));
  api.close();
  return answer as T;
}

Future<List<Json>> listOf(WidgetTester tester, MockCoolify mock, String path) =>
    ask(tester, mock, (api) => api.getList(path));

Future<void> tapOn(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await settle(tester);
}

Future<void> tapText(WidgetTester tester, String text) => tapOn(tester, find.text(text).last);

/// Types into the field with this label; a required one shows a star.
Future<void> type(WidgetTester tester, String label, String value) async {
  final field = find.byWidgetPredicate(
    (w) => w is Semantics && (w.properties.label == label || w.properties.label == '$label *') && w.child is TextField,
  );
  await tester.ensureVisible(field.last);
  await tester.enterText(find.descendant(of: field.last, matching: find.byType(TextField)), value);
  await tester.pump();
}
