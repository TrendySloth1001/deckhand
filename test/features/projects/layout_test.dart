import 'package:deckhand/core/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app.dart';
import 'support.dart';

/// Any overflow while drawing fails these.
void main() {
  for (final (name, size, scale, brightness) in const [
    ('small with large text', Size(320, 640), 2.0, Brightness.light),
    ('phone, dark', Size(390, 844), 1.0, Brightness.dark),
    ('tablet', Size(1200, 900), 1.0, Brightness.light),
  ]) {
    Future<void> scrollThrough(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.drag(find.byType(Scrollable).last, const Offset(0, -500), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    screenTest('screens: $name', (tester) async {
      final mock = await startMock(tester);
      final app = await openScreen(tester, mock, Routes.projects, size: size, textScale: scale, brightness: brightness);
      final sources = Routes.settings('sources');
      for (final (path, tab) in [
        (Routes.projects, null),
        (Routes.project(long), null),
        (Routes.project(long), 'Settings'),
        (Routes.project(empty), null),
        (Routes.environment(long, 'production'), null),
        (Routes.environment(shop, shopProduction), null),
        (Routes.environment(shop, shopProduction), 'Settings'),
        (Routes.environment(empty, emptyProduction), null),
        (Routes.newResource(empty, emptyProduction), null),
        (sources, null),
        ('$sources/github/2', null),
        ('$sources/github/2', 'Repositories'),
        ('$sources/gitea/1', null),
      ]) {
        app.read(routerProvider).go(path);
        await settle(tester, rounds: 8);
        if (tab != null) await tapOn(tester, find.text(tab).last);
        expect(find.bySemanticsLabel('Loading'), findsNothing, reason: path);
        await scrollThrough(tester);
        expect(tester.takeException(), isNull, reason: '$path $tab');
      }
    });

    screenTest('steps, form and menu: $name', (tester) async {
      final mock = await startMock(tester);
      final app = await openScreen(
        tester,
        mock,
        Routes.newResource(long, 'production'),
        size: size,
        textScale: scale,
        brightness: brightness,
      );
      await type2(tester, 'GitHub');
      await tapText(tester, 'Git repository with a GitHub App');
      await tapText(tester, 'example-deployer');
      await tapText(tester, 'acme-example/transactional-messages-gateway-with-retries-and-delivery-reports');
      await tapText(tester, 'feature/new-checkout');
      expect(find.text('New application'), findsOneWidget);
      await scrollThrough(tester);
      await tapText(tester, 'Cancel');
      app.read(routerProvider).go(Routes.environment(shop, shopProduction));
      await settle(tester);
      await tapOn(tester, find.byTooltip('Actions for storefront'));
      expect(find.text('Redeploy'), findsOneWidget);
    });
  }
}

/// Filters the type list, so that the row is built.
Future<void> type2(WidgetTester tester, String query) async {
  await tester.enterText(find.byType(TextField).first, query);
  await settle(tester, rounds: 3);
}
