import 'dart:async';

import 'package:deckhand/core/auth/app_lock.dart';
import 'package:deckhand/core/device/steady_clock.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class Owner implements DeviceAuth {
  int asked = 0;
  bool accepts = true;

  /// Set to leave the question open.
  Completer<bool>? answer;
  @override
  Future<bool> available() async => true;
  @override
  Future<bool> confirm(String reason) async {
    asked++;
    return answer?.future ?? accepts;
  }
}

void main() {
  late Owner owner;
  Duration? now;
  Completer<Duration?>? late;
  late ProviderContainer app;
  AppLock lock() => app.read(appLockProvider.notifier);
  AppLockState state() => app.read(appLockProvider);

  void lockTest(String name, Future<void> Function(WidgetTester tester) body) => testWidgets(name, (tester) async {
    owner = Owner();
    now = const Duration(hours: 5);
    late = null;
    app = ProviderContainer(
      overrides: [
        deviceAuthProvider.overrideWithValue(owner),
        steadyClockProvider.overrideWithValue(() => late?.future ?? Future.value(now)),
      ],
    );
    expect(state(), AppLockState.locked);
    await lock().unlock();
    owner.asked = 0;
    await body(tester);
    app.dispose();
  });

  Future<void> move(WidgetTester tester, List<AppLifecycleState> states) async {
    for (final s in states) {
      tester.binding.handleAppLifecycleStateChanged(s);
      await tester.pump();
    }
  }

  Future<void> leave(WidgetTester t) =>
      move(t, const [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]);
  Future<void> comeBack(WidgetTester t) =>
      move(t, const [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]);

  for (final (what, change, after) in <(String, Duration? Function(Duration), AppLockState)>[
    ('59 seconds', (t) => t + const Duration(seconds: 59), AppLockState.unlocked),
    ('a minute', (t) => t + const Duration(minutes: 1), AppLockState.locked),
    ('a clock that went back', (t) => t - const Duration(hours: 1), AppLockState.locked),
    ('a clock that stopped answering', (t) => null, AppLockState.locked),
  ]) {
    lockTest('away for $what: ${after.name}', (tester) async {
      await leave(tester);
      now = change(now!);
      await comeBack(tester);
      expect(state(), after);
    });
  }

  lockTest('locks when the time of leaving was only told after coming back', (tester) async {
    late = Completer();
    await leave(tester);
    final answer = late!;
    late = null;
    await comeBack(tester);
    answer.complete(now);
    await tester.pump();
    expect(state(), AppLockState.locked);
  });

  lockTest('unlocking is not a confirmation, and a confirmation ends with time or by leaving', (tester) async {
    expect(await lock().confirm('Show'), true);
    expect(owner.asked, 1);
    now = now! + const Duration(seconds: 119);
    expect(await lock().confirm('Show'), true);
    expect(owner.asked, 1);
    now = now! + const Duration(seconds: 1);
    await lock().confirm('Show');
    expect(owner.asked, 2);

    now = now! - const Duration(hours: 1);
    owner.accepts = false;
    expect(await lock().confirm('Show'), false);
    expect(owner.asked, 3);

    owner.accepts = true;
    await lock().confirm('Show');
    await leave(tester);
    await comeBack(tester);
    expect(state(), AppLockState.unlocked);
    await lock().confirm('Show');
    expect(owner.asked, 5);
  });

  lockTest('a question left open does not keep the app open', (tester) async {
    owner.answer = Completer();
    final confirmed = lock().confirm('Show');
    await tester.pump();
    await leave(tester);
    now = now! + const Duration(minutes: 2);
    await comeBack(tester);
    owner.answer!.complete(false);
    expect(await confirmed, false);
    expect(state(), AppLockState.locked);
  });

  lockTest('an answer on a screen that hides the app keeps it open', (tester) async {
    owner.answer = Completer();
    final confirmed = lock().confirm('Show');
    await tester.pump();
    await leave(tester);
    now = now! + const Duration(minutes: 2);
    owner.answer!.complete(true);
    expect(await confirmed, true);
    await comeBack(tester);
    expect(state(), AppLockState.unlocked);
  });
}
