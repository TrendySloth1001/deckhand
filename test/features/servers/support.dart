import 'package:deckhand/core/api/json.dart';
import 'package:deckhand/core/api/providers.dart';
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

export 'package:flutter_test/flutter_test.dart';

export '../../../tool/mock/mock_coolify.dart';
export '../../support/app.dart';

final mainServer = 'servermain'.padRight(24, '0');
final edgeServer = 'serveredge'.padRight(24, '0');

const tabs = [
  'overview',
  'system',
  'resources',
  'proxy',
  'cleanup',
  'sentinel',
  'settings',
  'security',
  'tunnel',
  'drains',
  'registries',
  'destinations',
  'domains',
  'manage',
];

/// Like testWidgets, with a pretend Coolify. Closes the app's connections inside the test, because
/// the framework looks for timers before it runs tear-downs.
void appTest(
  String name,
  String location,
  Future<void> Function(WidgetTester tester, ProviderContainer app) body, {
  Size size = const Size(390, 844),
  double textScale = 1,
  Brightness brightness = Brightness.light,
  String token = MockCoolify.rootToken,
}) => testWidgets(name, (tester) async {
  final mock = (await tester.runAsync(() => MockCoolify.start(speed: 50)))!;
  addTearDown(() => tester.runAsync(mock.stop));
  final app = await openApp(
    tester,
    mock,
    location,
    size: size,
    textScale: textScale,
    brightness: brightness,
    token: token,
  );
  try {
    await body(tester, app);
  } finally {
    await tester.pumpWidget(const SizedBox());
    app.dispose();
    await tester.pump();
  }
});

extension Drive on WidgetTester {
  /// Scrolls to it, taps it and lets requests finish.
  Future<void> hit(Object what) async {
    final found = what is Finder ? what : find.text(what as String);
    await ensureVisible(found.last);
    await pump();
    await tap(found.last);
    await settle(this);
  }

  /// Types into the field with this label, or this hint when it has no label.
  Future<void> fill(String name, String text) async {
    final field = find.byWidgetPredicate((w) => w is AppTextField && (w.label ?? w.hint) == name).last;
    await ensureVisible(field);
    await enterText(find.descendant(of: field, matching: find.byType(TextField)), text);
    await pump();
  }

  /// Opens the edit form of the section with this title.
  Future<void> edit(String section) async {
    final title = find.text(section);
    final row = find.ancestor(of: title.first, matching: find.byType(Row)).first;
    await hit(find.descendant(of: row, matching: find.text('Edit')));
  }

  /// What the pretend Coolify holds now.
  Future<Json> ask(ProviderContainer c, String path) async =>
      (await runAsync(() => c.read(apiProvider).getObject(path)))!;
  Future<List<Json>> askList(ProviderContainer c, String path) async =>
      (await runAsync(() => c.read(apiProvider).getList(path)))!;

  Future<void> go(ProviderContainer c, String location) async {
    c.read(routerProvider).go(location);
    // Some pages load a list first and then what belongs to it.
    for (var i = 0; i < 8; i++) {
      await settle(this, rounds: 4);
      if (find.bySemanticsLabel('Loading').evaluate().isEmpty) break;
    }
  }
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
