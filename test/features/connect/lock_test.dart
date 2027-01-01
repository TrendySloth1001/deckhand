import 'package:deckhand/core/auth/app_lock.dart';
import 'package:deckhand/core/auth/session.dart';
import 'package:deckhand/core/router.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app.dart';
import 'support.dart';

/// Locks, with an owner who doesn't unlock.
Future<void> lockAndRefuse(WidgetTester tester, Phone phone) async {
  phone.owner.accepts = false;
  phone.lock();
  await settle(tester, rounds: 4);
  expect(find.text('Deckhand is locked'), findsOneWidget);
}

Future<void> moveTo(WidgetTester tester, List<AppLifecycleState> states) async {
  for (final s in states) {
    tester.binding.handleAppLifecycleStateChanged(s);
    await tester.pump();
  }
}

const leave = [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused];
const comeBack = [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed];

/// Taps all over the screen except on the Unlock button.
Future<void> tapEverywhere(WidgetTester tester) async {
  final size = tester.view.physicalSize;
  final unlock = tester.getRect(button('Unlock')).inflate(4);
  for (var y = 10.0; y < size.height; y += 40) {
    for (var x = 10.0; x < size.width; x += 60) {
      if (!unlock.contains(Offset(x, y))) await tester.tapAt(Offset(x, y));
    }
  }
  await settle(tester, rounds: 4);
}

void main() {
  phoneTest('nothing behind the lock is seen, read out or tapped', (tester, phone) async {
    final handle = tester.ensureSemantics();
    expect(spoken(tester), contains('Test Coolify'));
    await lockAndRefuse(tester, phone);

    final said = spoken(tester);
    expect(said, contains('Deckhand is locked'));
    for (final hidden in ['Test Coolify', 'Connections', 'Lock now', phone.mock.url]) {
      expect(said, isNot(contains(hidden)));
    }

    // The cover is solid and as large as the screen.
    final cover = find.ancestor(of: find.text('Deckhand is locked'), matching: find.byType(Material)).last;
    expect(tester.getRect(cover), Offset.zero & tester.view.physicalSize);
    expect(tester.widget<Material>(cover).color!.a, 1);
    expect(find.text('Test Coolify').hitTestable(), findsNothing);

    final before = phone.app.read(routerProvider).state.uri;
    await tapEverywhere(tester);
    expect(phone.app.read(routerProvider).state.uri, before);
    expect(find.byType(SheetBody), findsNothing);
    expect(phone.app.read(appLockProvider), AppLockState.locked);
    handle.dispose();
  });

  phoneTest('an open form is covered too, loses the keyboard, and is still there after unlocking', (
    tester,
    phone,
  ) async {
    final handle = tester.ensureSemantics();
    await tap(tester, find.text('Test Coolify'));
    await tap(tester, find.text('Rename'));
    await type(tester, 'Name', 'Half written');
    expect(tester.testTextInput.isVisible, true);
    await lockAndRefuse(tester, phone);
    expect(tester.testTextInput.isVisible, false);
    expect(find.byType(TextField).hitTestable(), findsNothing);
    expect(spoken(tester), isNot(contains('Half written')));
    await tapEverywhere(tester);

    phone.owner.accepts = true;
    await tap(tester, button('Unlock'));
    expect(find.text('Deckhand is locked'), findsNothing);
    expect(find.text('Half written'), findsOneWidget);
    expect(spoken(tester), contains('Half written'));
    handle.dispose();
  });

  phoneTest('going back while locked leaves the app and closes nothing', (tester, phone) async {
    await tap(tester, button('Add'));
    expect(find.text('Add a Coolify'), findsOneWidget);
    final calls = catchCalls(tester, 'flutter/platform');
    List<Object?> handlesBack() => [
      for (final c in calls)
        if (c.method == 'SystemNavigator.setFrameworkHandlesBack') c.arguments,
    ];
    await lockAndRefuse(tester, phone);
    expect(handlesBack(), [false]);
    await tester.binding.handlePopRoute();
    await settle(tester, rounds: 4);
    expect(calls.map((c) => c.method), contains('SystemNavigator.pop'));
    expect(find.text('Add a Coolify', skipOffstage: false), findsOneWidget);

    phone.owner.accepts = true;
    await tap(tester, button('Unlock'));
    expect(handlesBack(), [false, true]);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Add a Coolify'), findsNothing);
  });

  phoneTest('asks by itself, and stays locked when refused', (tester, phone) async {
    await lockAndRefuse(tester, phone);
    expect(phone.owner.asked, ['Unlock Deckhand']);
    await tap(tester, button('Unlock'));
    expect(phone.owner.asked, hasLength(2));
    expect(find.text('Deckhand is locked'), findsOneWidget);
  });

  phoneTest('a phone without a screen lock stays locked and says why', (tester, phone) async {
    phone.owner.hasLock = false;
    phone.lock();
    await settle(tester, rounds: 4);
    expect(find.textContaining('This phone has no screen lock'), findsOneWidget);
    expect(phone.owner.asked, isEmpty);
    await tap(tester, button('Try again'));
    expect(phone.app.read(appLockProvider), AppLockState.locked);
  });

  phoneTest('the app switcher sees nothing, and a short absence does not lock', (tester, phone) async {
    final handle = tester.ensureSemantics();
    await moveTo(tester, leave.take(1).toList());
    expect(find.text('Test Coolify').hitTestable(), findsNothing);
    expect(spoken(tester), isNot(contains('Test Coolify')));
    await moveTo(tester, [...leave.skip(1), ...comeBack]);
    await settle(tester, rounds: 2);
    expect(find.text('Test Coolify').hitTestable(), findsOneWidget);
    expect(phone.owner.asked, isEmpty);
    handle.dispose();
  });

  phoneTest('the app starts locked', (tester, phone) async {
    phone.owner.accepts = false;
    phone.app.invalidate(appLockProvider);
    await settle(tester, rounds: 4);
    expect(find.text('Deckhand is locked'), findsOneWidget);
  });

  phoneTest('signed out there is nothing to lock', (tester, phone) async {
    await signOutOfAll(tester, phone);
    phone.owner.accepts = false;
    phone.lock();
    await settle(tester, rounds: 4);
    expect(find.text('Deckhand is locked'), findsNothing);
    expect(phone.app.read(sessionProvider).requireValue.active, null);
  });

  phoneTest('the lock draws on a small screen with large text', shape: (const Size(320, 640), 2, Brightness.dark), (
    tester,
    phone,
  ) async {
    phone.owner.hasLock = false;
    phone.lock();
    await settle(tester, rounds: 4);
    expect(tester.takeException(), isNull);
  });
}
