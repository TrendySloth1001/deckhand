import 'package:deckhand/core/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/mock/mock_coolify.dart';
import '../../support/app.dart';
import 'support.dart';

const tall = Size(390, 3000);

Future<void> type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField).first, text);
  await tester.pump(const Duration(milliseconds: 400));
  await settle(tester, rounds: 6);
}

void main() {
  appTest('search finds every kind of thing and opens it', (tester) async {
    final mock = await startMock(tester);
    final app = await openApp(tester, mock, Routes.search, size: tall);
    expect(find.text('Pages'), findsOneWidget);
    for (final (query, group, hit) in [
      ('online', 'Projects', 'Online shop'),
      ('apps-m', 'Servers', 'apps-main'),
      ('checkout.example', 'Applications', 'checkout-api'),
      ('mongodb', 'Databases', 'tools-mongo'),
      ('wiki', 'Services', 'team-wiki'),
      ('nightly', 'Tags', 'nightly'),
      ('theme', 'Pages', 'Appearance'),
    ]) {
      await type(tester, query);
      expect(find.text(group), findsOneWidget, reason: query);
      expect(find.text(hit), findsWidgets, reason: query);
    }
    await type(tester, 'zzz');
    expect(find.textContaining('Nothing found'), findsOneWidget);
    await type(tester, 'checkout-api');
    await tapAndSettle(tester, find.text('checkout-api').last);
    expect(app.read(routerProvider).state.uri.path, Routes.application(id('appcheckout')));
  });

  appTest('the audit log pages, filters and shows an event', (tester) async {
    final mock = await startMock(tester);
    await openApp(tester, mock, Routes.audit, size: tall);
    expect(find.text('1–25 of 72'), findsOneWidget);
    await tapAndSettle(tester, find.byTooltip('Next page'));
    expect(find.text('26–50 of 72'), findsOneWidget);
    await choose(tester, 'Source', 'Scheduler');
    expect(find.text('Database backup failed'), findsWidgets);
    expect(find.text('Deployment triggered'), findsNothing);
    await choose(tester, 'Source', 'All sources');
    await choose(tester, 'Action', 'Settings updated');
    await tapAndSettle(tester, find.text('Application settings updated').first);
    expect(find.text('192.0.2.77'), findsOneWidget);
    expect(find.text('Changed fields'), findsOneWidget);
    expect(find.text('Open checkout-api'), findsOneWidget);
    await tapAndSettle(tester, find.byTooltip('Close'));
    await type(tester, 'nothing like this');
    expect(find.text('No activity found'), findsOneWidget);
  });

  appTest('the audit log says what a limited token misses', (tester) async {
    final mock = await startMock(tester);
    await openApp(tester, mock, Routes.audit, size: tall, token: MockCoolify.readToken);
    await tapAndSettle(tester, find.text('Deployment triggered').first);
    expect(find.textContaining('read:sensitive'), findsOneWidget);
    expect(find.text('IP address'), findsNothing);
  });

  appTest('vulnerabilities by resource, status and severity', (tester) async {
    final mock = await startMock(tester);
    await openApp(tester, mock, Routes.vulnerabilities, size: tall);
    expect(find.text('guides'), findsNothing);
    await tapAndSettle(tester, find.text('Show'));
    expect(find.text('guides'), findsOneWidget);
    await choose(tester, 'Severity', 'Critical');
    expect(find.text('checkout-api'), findsOneWidget);
    expect(find.text('storefront'), findsNothing);
    await tapAndSettle(tester, find.text('checkout-api'));
    expect(find.text('What to do'), findsOneWidget);
    expect(find.text('EXAMPLE-2026-1002'), findsOneWidget);
    await choose(tester, 'Severity', 'Critical');
    expect(find.text('EXAMPLE-2026-1002'), findsNothing);
    await tapAndSettle(tester, find.text('EXAMPLE-2026-1001'));
    expect(find.text('Known exploited'), findsOneWidget);
    expect(find.text('Read the advisory'), findsOneWidget);
  });

  appTest('a resource that is not scanned says why', (tester) async {
    final mock = await startMock(tester);
    await openApp(tester, mock, '/vulnerabilities/application/${id('appguides')}');
    expect(find.text('Not scanned'), findsOneWidget);
    expect(find.text('Open server'), findsOneWidget);
  });

  appTest('errors can be tried again', (tester) async {
    final mock = await startMock(tester);
    final app = await openApp(tester, mock, Routes.audit, token: 'wrong');
    for (final route in [Routes.audit, Routes.vulnerabilities, Routes.search, Routes.activity]) {
      app.read(routerProvider).go(route);
      await settle(tester);
      expect(find.text('Try again'), findsWidgets, reason: route);
    }
  });
}
