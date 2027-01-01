import 'package:deckhand/core/auth/app_lock.dart';
import 'package:deckhand/core/auth/session.dart';
import 'package:deckhand/core/storage/prefs.dart';
import 'package:deckhand/core/storage/secure_store.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/mock/mock_coolify.dart';
import '../../support/app.dart';

/// A phone whose owner answers the unlock question as told.
class FakePhone implements DeviceAuth {
  bool hasLock = true;
  bool accepts = true;
  final asked = <String>[];

  @override
  Future<bool> available() async => hasLock;
  @override
  Future<bool> confirm(String reason) async {
    asked.add(reason);
    return accepts;
  }
}

class Phone {
  Phone(this.app, this.mock, this.owner);
  final ProviderContainer app;
  final MockCoolify mock;
  final FakePhone owner;

  Session get session => app.read(sessionProvider).requireValue;
  String get stored => (app.read(secureStoreProvider) as MemorySecureStore).values['connections.v1'] ?? '';
  Future<void> corrupt() => app.read(secureStoreProvider).write('connections.v1', '{broken');
  void lock() => app.read(appLockProvider.notifier).lock();
}

/// Opens the signed-in and unlocked app on a [FakePhone], and closes it before the test ends,
/// because some screens refresh themselves.
void phoneTest(
  String name,
  Future<void> Function(WidgetTester tester, Phone phone) body, {
  String location = '/more/connections',
  (Size, double, Brightness) shape = (const Size(390, 844), 1, Brightness.light),
}) => testWidgets(name, (tester) async {
  final mock = (await tester.runAsync(() => MockCoolify.start(speed: 50)))!;
  addTearDown(() => tester.runAsync(mock.stop));
  final (size, scale, brightness) = shape;
  final app = await openApp(tester, mock, location, size: size, textScale: scale, brightness: brightness);
  final owner = FakePhone();
  app.updateOverrides([
    prefsProvider.overrideWithValue(app.read(prefsProvider)),
    secureStoreProvider.overrideWithValue(app.read(secureStoreProvider)),
    deviceAuthProvider.overrideWithValue(owner),
  ]);
  await settle(tester, rounds: 2);
  await body(tester, Phone(app, mock, owner));
  await tester.pumpWidget(const SizedBox());
  app.dispose();
  // Requests that were cut off end now, and not in the check for timers that are still running.
  await settle(tester, rounds: 2);
});

Future<void> signOutOfAll(WidgetTester tester, Phone phone) async {
  for (final c in phone.session.connections) {
    await tester.runAsync(() => phone.app.read(sessionProvider.notifier).signOut(c.id));
  }
  await settle(tester);
}

/// Everything a screen reader could reach now.
String spoken(WidgetTester tester) =>
    tester.semantics.simulatedAccessibilityTraversal().map((n) => '${n.label} ${n.value} ${n.tooltip}').join('\n');

/// Catches one platform channel, and gives back the calls.
List<MethodCall> catchCalls(WidgetTester tester, String name, {Object? answer}) {
  final calls = <MethodCall>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  final channel = name == 'flutter/platform' ? SystemChannels.platform : MethodChannel(name);
  messenger.setMockMethodCallHandler(channel, (c) async {
    calls.add(c);
    return answer;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  return calls;
}

Finder button(String label) => find.widgetWithText(AppButton, label);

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
