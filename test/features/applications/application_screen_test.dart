import 'package:deckhand/ui/ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  appTest('overview shows what it is, where it is and its latest deployment', appPath('appstorefront'), (
    tester,
    t,
  ) async {
    expect(find.text('storefront'), findsWidgets);
    expect(find.textContaining('Online shop / production'), findsOneWidget);
    expect(find.text('acme-example/storefront'), findsOneWidget);
    expect(find.text('Deploy'), findsOneWidget);
    expect(find.text('Stop'), findsOneWidget);
    await tester.drag(find.text('Repository'), const Offset(0, -600));
    await settle(tester, rounds: 2);
    expect(find.text('Latest deployment'), findsOneWidget);
    expect(find.text('https://shop.example.com'), findsOneWidget);
  });

  appTest('every tab opens', appPath('appstorefront'), (tester, t) async {
    const tabs = {
      'Deployments': 'History',
      'Settings': 'Build & deploy',
      'Previews': 'Preview #41',
      'Servers': 'Primary, network',
      'DNS': 'shop.example.com',
      'Security': 'Findings',
    };
    for (final tab in ['Environment', 'Storage', 'Tasks', 'Containers', 'Manage', 'Logs']) {
      await t.tap(find.descendant(of: find.byType(AppTabs), matching: find.text(tab)));
      expect(find.text("Couldn't load this"), findsNothing, reason: tab);
    }
    for (final MapEntry(key: tab, value: text) in tabs.entries) {
      await t.tap(find.descendant(of: find.byType(AppTabs), matching: find.text(tab)));
      expect(find.textContaining(text), findsWidgets, reason: tab);
    }
  });

  appTest('a missing application says so', appPath('nothing'), (tester, t) async {
    expect(find.text('Not found'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  appTest('deploying, restarting and stopping reach Coolify', appPath('appstorefront'), (tester, t) async {
    Future<Map<String, dynamic>> latest() async =>
        (await t.ask((api) => api.getObject('/deployments/applications/${uid('appstorefront')}')))['deployments'][0]
            as Map<String, dynamic>;

    await t.tap(find.byTooltip('More actions'));
    await t.tapText('Deploy without cache');
    expect((await latest())['force_rebuild'], true);

    await openTab(t);
    await t.tapButton('Restart');
    await t.tapButton('Restart');
    expect((await latest())['restart_only'], true);

    await openTab(t);
    await t.tapButton('Stop');
    expect(find.text('Stop storefront?'), findsOneWidget);
    await t.tapButton('Stop');
    await settle(tester);
    expect((await t.app('appstorefront'))['status'], startsWith('exited'));
  });

  appTest('a stopped application offers Deploy and Start', appPath('appguides'), (tester, t) async {
    expect(find.widgetWithText(AppButton, 'Start'), findsOneWidget);
    expect(find.widgetWithText(AppButton, 'Stop'), findsNothing);
    await t.tapButton('Start');
    final all = await t.ask((api) => api.getObject('/deployments/applications/${uid('appguides')}'));
    expect(all['count'], 2);
  });

  appTest('history has pages, and an old version can be rolled back to', appPath('appstorefront', tab: 'deployments'), (
    tester,
    t,
  ) async {
    final total = (await t.ask((api) => api.getObject('/deployments/applications/${uid('appstorefront')}')))['count'];
    expect(find.text('$total in total'), findsOneWidget);
    await t.show(find.text('1–10 of $total'));
    await t.tap(find.byTooltip('Next page'));
    await t.show(find.text('11–20 of $total'));

    await tester.drag(find.text('11–20 of $total'), const Offset(0, 3000));
    await settle(tester, rounds: 3);
    await t.tapText('Rollback');
    expect(find.text('Current'), findsOneWidget);
    await t.tapButton('Roll back');
    await t.tapButton('Roll back');
    final now = await t.ask((api) => api.getObject('/deployments/applications/${uid('appstorefront')}'));
    expect(now['count'], total + 1);
    expect(now['deployments'][0]['rollback'], true);
  });
}

/// Back to the application after a deployment page opened on top of it.
Future<void> openTab(AppTester t) => openAgain(t, appPath('appstorefront'));
