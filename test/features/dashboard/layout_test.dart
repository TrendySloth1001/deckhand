import 'package:deckhand/core/router.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app.dart';
import 'support.dart';

/// Every screen of the section. An overflow while drawing or scrolling fails the test.
void main() {
  final screens = {
    Routes.home: 'Recent deployments',
    Routes.activity: 'Recent',
    Routes.deployment(id('deployfailed')): 'Redeploy',
    Routes.search: 'Pages',
    Routes.audit: 'Deployment triggered',
    Routes.vulnerabilities: 'checkout-api',
    '/vulnerabilities/application/${id('appcheckout')}': 'What to do',
  };
  const looks = [
    ('small phone with large text', Size(320, 640), 2.0, Brightness.light),
    ('dark phone', Size(390, 844), 1.0, Brightness.dark),
    ('tablet', Size(1200, 900), 1.0, Brightness.light),
  ];
  for (final (name, size, scale, brightness) in looks) {
    testApp('fits on a $name', (tester) async {
      final mock = await startMock(tester);
      final app = await openApp(tester, mock, Routes.home, size: size, textScale: scale, brightness: brightness);
      for (final MapEntry(key: route, value: text) in screens.entries) {
        app.read(routerProvider).go(route);
        await settle(tester);
        final scroll = find
            .descendant(
              of: find.byType(AppPage),
              matching: find.byWidgetPredicate(
                (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
              ),
            )
            .first;
        if (find.text(text).evaluate().isEmpty) {
          await tester.scrollUntilVisible(find.text(text), 250, scrollable: scroll, maxScrolls: 60);
        }
        expect(find.text(text), findsWidgets, reason: route);
        for (var i = 0; i < 12; i++) {
          await tester.drag(scroll, const Offset(0, -500), warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(tester.takeException(), isNull, reason: route);
      }

      // What opens on top of the screens.
      app.read(routerProvider).go(Routes.deployment(id('deployfailed')));
      await settle(tester);
      if (find.text('Details').evaluate().length == 1 && size.width < 1000) {
        await tapAndSettle(tester, find.text('Details'));
      }
      expect(find.text('Triggered by'), findsOneWidget);
      app.read(routerProvider).go(Routes.activity);
      await settle(tester);
      await tapAndSettle(tester, find.byTooltip('Deploy'));
      expect(find.text('Deploy by'), findsOneWidget);
      await tapAndSettle(tester, find.byTooltip('Close'));
      app.read(routerProvider).go(Routes.audit);
      await settle(tester);
      await tapAndSettle(tester, find.text('Deployment triggered').first);
      expect(find.text('Who'), findsOneWidget);
      await tapAndSettle(tester, find.byTooltip('Close'));
    });
  }
}
