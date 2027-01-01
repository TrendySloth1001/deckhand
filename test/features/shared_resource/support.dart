import 'package:deckhand/core/api/api_client.dart';
import 'package:deckhand/core/auth/app_lock.dart';
import 'package:deckhand/core/router.dart';
import 'package:deckhand/app.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/mock/mock_coolify.dart';
import '../../support/app.dart';

export 'package:deckhand/core/api/json.dart';
export 'package:deckhand/core/router.dart' show Routes;
export 'package:deckhand/ui/ui.dart';
export 'package:flutter/material.dart' hide Tab;
export 'package:flutter_test/flutter_test.dart';

export '../../../tool/mock/mock_coolify.dart';
export '../../support/app.dart';

/// Answers the phone's question, and remembers what was asked.
class Asked extends AppLock {
  Asked(this.yes);
  bool yes;
  final reasons = <String>[];
  @override
  AppLockState build() => AppLockState.unlocked;
  @override
  Future<bool> confirm(String reason) async {
    reasons.add(reason);
    return yes;
  }
}

/// Uuids in the mock are a name padded with zeros.
String id(String name) => name.padRight(24, '0');

final shop = id('appstorefront'), wiki = id('servicewiki'), postgres = id('dbshoppostgres');

class T {
  T(this.tester, this.mock) : api = ApiClient(baseUrl: mock.url, token: MockCoolify.rootToken);
  final WidgetTester tester;
  final MockCoolify mock;

  /// Reads and changes the mock directly, past the app.
  final ApiClient api;
  ProviderContainer? _container;

  Future<void> open(
    String location, {
    Size size = const Size(390, 844),
    double textScale = 1,
    Brightness brightness = Brightness.light,
    String token = MockCoolify.rootToken,
  }) async {
    _container = await openApp(
      tester,
      mock,
      location,
      size: size,
      textScale: textScale,
      brightness: brightness,
      token: token,
    );
  }

  ProviderContainer get app => _container!;

  /// Opens [location] again in an app whose owner can say no. The real one doesn't ask again for two
  /// minutes after unlocking, which would hide a missing question.
  Future<Asked> openAsked(String location, {bool yes = false}) async {
    await open(Routes.home);
    final asked = Asked(yes);
    final inner = ProviderContainer(
      parent: _container,
      retry: (_, _) => null,
      overrides: [appLockProvider.overrideWith(() => asked)],
    );
    addTearDown(inner.dispose);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(UncontrolledProviderScope(container: inner, child: const DeckhandApp()));
    await go(location);
    return asked;
  }

  Future<void> go(String location) async {
    _container!.read(routerProvider).go(location);
    await settle(tester);
  }

  Future<R> ask<R>(Future<R> Function(ApiClient api) call) async => (await tester.runAsync(() => call(api))) as R;

  Future<void> tap(Finder finder) async {
    final visible = finder.hitTestable().evaluate().isNotEmpty ? finder.hitTestable().last : finder.last;
    await tester.ensureVisible(visible);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(visible);
    await settle(tester);
  }

  Future<void> tapText(String text) => tap(find.text(text));
  Future<void> press(String label) => tap(find.widgetWithText(AppButton, label));
  Future<void> icon(String label) => tap(find.byTooltip(label));
  Future<void> toggle(String label) => tap(find.widgetWithText(AppSwitchRow, label));

  /// A button in the section called [title].
  Future<void> pressIn(String title, String label) =>
      tap(find.descendant(of: find.widgetWithText(AppSection, title), matching: find.widgetWithText(AppButton, label)));

  /// Scrolls the page until a lazily built part exists.
  Future<void> reveal(Finder finder) async {
    for (var i = 0; i < 20 && finder.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(ListView).last, const Offset(0, -400));
      await settle(tester, rounds: 2);
    }
    await tester.ensureVisible(finder.first);
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> type(String label, String text) async {
    final field = find.descendant(
      of: find.byWidgetPredicate((w) => w is AppTextField && (w.label == label || w.label == '$label *')),
      matching: find.byType(EditableText),
    );
    await tester.ensureVisible(field.first);
    await tester.enterText(field.first, text);
    await tester.pump();
  }

  /// Picks [option] in the field labelled [label].
  Future<void> pick(String label, String option) async {
    final field = find.byWidgetPredicate((w) => w is AppSelect && (w.label == label || w.label == '$label *'));
    await tap(find.descendant(of: field, matching: find.byType(InkWell)));
    await tapText(option);
  }

  /// Types the name that a delete dialog asks for, and agrees.
  Future<void> agree(String name, {String button = 'Delete'}) async {
    await tester.enterText(find.byType(EditableText).last, name);
    await tester.pump();
    await press(button);
  }
}

/// A test with its own mock. Closes the app before Flutter looks for timers that still run.
void appTest(String name, Future<void> Function(T t) body) => testWidgets(name, (tester) async {
  final mock = (await tester.runAsync(() => MockCoolify.start(speed: 50)))!;
  addTearDown(() => tester.runAsync(mock.stop));
  final t = T(tester, mock);
  addTearDown(t.api.close);
  await body(t);
  await tester.pumpWidget(const SizedBox());
  t._container?.dispose();
  await tester.pump();
});
