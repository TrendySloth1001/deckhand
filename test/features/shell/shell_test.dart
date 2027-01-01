import 'package:deckhand/core/auth/session.dart';
import 'package:deckhand/core/router.dart';
import 'package:deckhand/features/dashboard/data/overview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/mock/mock_coolify.dart';
import '../../support/app.dart';

void main() {
  testApp('nothing of one Coolify is shown for another', (tester) async {
    final first = (await tester.runAsync(() => MockCoolify.start(speed: 50)))!;
    addTearDown(() => tester.runAsync(first.stop));
    final second = (await tester.runAsync(() => MockCoolify.start(speed: 50)))!;
    final app = await openApp(tester, first, Routes.home, size: const Size(390, 3000));
    final session = app.read(sessionProvider.notifier);
    await tester.runAsync(() => session.signIn(address: second.url, token: MockCoolify.rootToken, name: 'Second'));
    await settle(tester);
    await tester.runAsync(() => session.switchTo('test'));
    await settle(tester);
    final server = app.read(homeServersProvider).requireValue.first.name;
    expect(find.text(server), findsWidgets);

    // The second one is down, so nothing of its own can replace what was there.
    await tester.runAsync(second.stop);
    final other = app.read(sessionProvider).requireValue.connections.firstWhere((c) => c.name == 'Second');
    await tester.runAsync(() => session.switchTo(other.id));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.text(server), findsNothing);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
    }
    await settle(tester);
    expect(find.text('Second'), findsOneWidget);
    expect(find.text(server), findsNothing);
    expect(find.textContaining('loaded before'), findsNothing);
    expect(find.text('No connection'), findsWidgets);

    // Renaming is the same Coolify, so its screens stay.
    await tester.runAsync(() => session.switchTo('test'));
    await settle(tester);
    await tester.runAsync(() => session.rename('test', 'Renamed'));
    await tester.pump();
    expect(find.text(server), findsWidgets);
  });

  testApp('the side menu shows More for the pages that More lists', (tester) async {
    final mock = (await tester.runAsync(() => MockCoolify.start(speed: 50)))!;
    addTearDown(() => tester.runAsync(mock.stop));
    final app = await openApp(tester, mock, Routes.more, size: const Size(820, 1100));
    for (final (path, tab) in [
      (Routes.audit, 'More'),
      (Routes.vulnerabilities, 'More'),
      (Routes.terminal, 'More'),
      (Routes.search, 'Home'),
      (Routes.servers, 'Servers'),
    ]) {
      app.read(routerProvider).go(path);
      await settle(tester, rounds: 4);
      final item = find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.selected == true && w.properties.label == tab,
      );
      expect(item, findsOneWidget, reason: path);
    }
  });
}
