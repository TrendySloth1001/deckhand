import 'package:deckhand/core/auth/session.dart';
import 'package:deckhand/core/router.dart';
import 'package:deckhand/features/dashboard/data/overview.dart';
import 'package:deckhand/features/shell/app_shell.dart';
import 'package:deckhand/ui/ui.dart';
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

  testApp('the floating bar never covers the end of a page or a message', (tester) async {
    final mock = (await tester.runAsync(() => MockCoolify.start(speed: 50)))!;
    addTearDown(() => tester.runAsync(mock.stop));
    for (final (size, scale) in [(const Size(390, 844), 1.0), (const Size(320, 568), 2.0)]) {
      final app = await openApp(tester, mock, Routes.home, size: size, textScale: scale);
      for (final tab in ['Apps', 'Servers', 'Activity', 'More', 'Home']) {
        await tester.tap(find.descendant(of: find.byType(FloatingBar), matching: find.byTooltip(tab)));
        await settle(tester);
        final top = tester.getTopLeft(find.byType(FloatingBar)).dy;
        final list = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
        for (var i = 0; i < 20 && list.pixels < list.maxScrollExtent; i++) {
          list.jumpTo(list.maxScrollExtent);
          await tester.pump();
        }
        final texts = find.descendant(of: find.byType(AppPage), matching: find.byType(Text));
        final last = [for (final e in texts.evaluate()) tester.getBottomLeft(find.byWidget(e.widget).last).dy];
        expect(last.reduce((a, b) => a > b ? a : b), lessThan(top), reason: '$tab at $size');
        expect(tester.takeException(), isNull);
      }
      toast(tester.element(find.byType(AppPage)), 'A message');
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(
        tester.getBottomLeft(find.text('A message')).dy,
        lessThan(tester.getTopLeft(find.byType(FloatingBar)).dy),
      );
      app.read(routerProvider).go(Routes.search);
      await settle(tester, rounds: 4);
      expect(find.byType(FloatingBar), findsNothing);
    }
  });
}
