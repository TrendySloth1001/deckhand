import 'package:deckhand/core/api/api_client.dart';
import 'package:deckhand/core/auth/app_lock.dart';
import 'package:deckhand/core/router.dart';
import 'package:deckhand/core/storage/prefs.dart';
import 'package:deckhand/core/storage/secure_store.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/mock/mock_coolify.dart';
import '../../support/app.dart';

export '../../../tool/mock/mock_coolify.dart';
export '../../support/app.dart';
export 'package:deckhand/core/router.dart' show routerProvider;

/// Uuids in the mock are a name padded with zeros.
String uid(String name) => name.padRight(24, '0');
String appPath(String name, {String? tab}) => '/applications/${uid(name)}${tab == null ? '' : '?tab=$tab'}';
String settingsPath(String name, String section) => '/applications/${uid(name)}/settings/$section';

class AppTester {
  AppTester(this.tester, this.mock) : api = ApiClient(baseUrl: mock.url, token: MockCoolify.rootToken);
  final WidgetTester tester;
  final MockCoolify mock;
  final ApiClient api;
  late ProviderContainer container;

  static Future<AppTester> start(WidgetTester tester, String location, {String token = MockCoolify.rootToken}) async {
    final mock = (await tester.runAsync(() => MockCoolify.start(speed: 50)))!;
    addTearDown(() => tester.runAsync(mock.stop));
    final t = AppTester(tester, mock);
    addTearDown(t.api.close);
    t.container = await openApp(tester, mock, location, token: token);
    return t;
  }

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox());
    container.dispose();
    await tester.pump();
  }

  /// From now on [owner] answers when the app asks who is holding the phone.
  void answeredBy(DeviceAuth owner) => container.updateOverrides([
    prefsProvider.overrideWithValue(container.read(prefsProvider)),
    secureStoreProvider.overrideWithValue(container.read(secureStoreProvider)),
    deviceAuthProvider.overrideWithValue(owner),
  ]);

  /// Reads the mock's own state, past the app.
  Future<T> ask<T>(Future<T> Function(ApiClient api) call) async => (await tester.runAsync(() => call(api))) as T;
  Future<Map<String, dynamic>> app(String name) => ask((api) => api.getObject('/applications/${uid(name)}'));

  Future<void> tap(Finder finder) async {
    final target = finder.hitTestable().evaluate().isNotEmpty ? finder.hitTestable().first : finder.first;
    await tester.ensureVisible(target);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(target);
    await settle(tester);
  }

  Future<void> tapText(String text) => tap(find.text(text));

  Future<void> tapButton(String label) => tap(find.widgetWithText(AppButton, label).last);

  /// The Edit button of the section called [title].
  Future<void> edit(String title) => tap(
    find.descendant(of: find.widgetWithText(AppSection, title), matching: find.widgetWithText(AppButton, 'Edit')),
  );

  Future<void> type(String label, String text) async {
    final field = find.descendant(
      of: find.byWidgetPredicate((w) => w is AppTextField && (w.label == label || w.label == '$label *')),
      matching: find.byType(EditableText),
    );
    await tester.ensureVisible(field.first);
    await tester.enterText(field.first, text);
    await tester.pump();
  }

  Future<void> show(Finder finder) async {
    await tester.scrollUntilVisible(finder, 250, scrollable: find.byType(Scrollable).last);
    await tester.pump();
  }
}

/// Says no to every question, and remembers them.
class Stranger implements DeviceAuth {
  final asked = <String>[];
  @override
  Future<bool> available() async => true;
  @override
  Future<bool> confirm(String reason) async {
    asked.add(reason);
    return false;
  }
}

/// A widget test that closes the app before Flutter looks for timers that still run.
void appTest(
  String name,
  String location,
  Future<void> Function(WidgetTester tester, AppTester t) body, {
  String token = MockCoolify.rootToken,
}) => testWidgets(name, (tester) async {
  final t = await AppTester.start(tester, location, token: token);
  await body(tester, t);
  await t.close();
});

/// Goes to [location] as if it were opened fresh.
Future<void> openAgain(AppTester t, String location) async {
  t.container.read(routerProvider).go(location);
  await settle(t.tester);
}
