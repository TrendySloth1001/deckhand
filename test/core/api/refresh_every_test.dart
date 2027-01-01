import 'package:deckhand/core/api/providers.dart';
import 'package:deckhand/core/auth/app_lock.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late int asked;
  late Duration takes;
  late bool fails;
  final provider = FutureProvider.autoDispose<int>((ref) {
    ref.refreshEvery(const Duration(seconds: 15));
    final n = ++asked;
    return Future.delayed(takes, () => fails ? throw StateError('no') : n);
  });

  ProviderContainer open(WidgetTester tester) {
    asked = 0;
    takes = const Duration(seconds: 1);
    fails = false;
    final app = ProviderContainer(retry: (_, _) => null, overrides: [deviceAuthProvider.overrideWithValue(NoAuth())]);
    addTearDown(app.dispose);
    return app;
  }

  testWidgets('an answer slower than the interval is shown, and asked for again only after it', (tester) async {
    final app = open(tester);
    takes = const Duration(seconds: 20);
    app.listen(provider, (_, _) {});
    await tester.pump(const Duration(seconds: 19));
    expect(asked, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(app.read(provider).value, 1);
    await tester.pump(const Duration(seconds: 14));
    expect(asked, 1);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(asked, 2);
    await tester.pump(const Duration(seconds: 19));
    expect(asked, 2);
    await tester.pump(const Duration(seconds: 1));
    expect(app.read(provider).value, 2);
    app.dispose();
  });

  testWidgets('goes on after an error', (tester) async {
    final app = open(tester);
    fails = true;
    app.listen(provider, (_, _) {});
    await tester.pump(const Duration(seconds: 1));
    expect(app.read(provider).hasError, true);
    fails = false;
    await tester.pump(const Duration(seconds: 15));
    await tester.pump(const Duration(seconds: 1));
    expect(app.read(provider).value, 2);
    app.dispose();
  });

  testWidgets('of two intervals, the shorter one counts', (tester) async {
    final app = open(tester);
    final quick = FutureProvider.autoDispose<int>((ref) async {
      ref.refreshEvery(const Duration(seconds: 15));
      await Future<void>.delayed(const Duration(seconds: 1));
      if (ref.mounted) ref.refreshEvery(const Duration(seconds: 3));
      return ++asked;
    });
    app.listen(quick, (_, _) {});
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));
    expect(asked, 2);
    app.dispose();
  });

  testWidgets('waits while the app is locked, and catches up once', (tester) async {
    final app = open(tester);
    final lock = app.read(appLockProvider.notifier);
    await lock.unlock();
    app.listen(provider, (_, _) {});
    await tester.pump(const Duration(seconds: 1));
    lock.lock();
    await tester.pump(const Duration(minutes: 2));
    expect(asked, 1);
    await lock.unlock();
    await tester.pump(const Duration(milliseconds: 1));
    expect(asked, 2);
    await tester.pump(const Duration(seconds: 1));
    expect(app.read(provider).value, 2);
    app.dispose();
  });

  testWidgets('waits while another app is in front', (tester) async {
    final app = open(tester);
    app.listen(provider, (_, _) {});
    await tester.pump(const Duration(seconds: 1));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump(const Duration(minutes: 2));
    expect(asked, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(asked, 2);
    app.dispose();
  });
}
