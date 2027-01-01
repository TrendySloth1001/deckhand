import 'package:deckhand/core/device/logos.dart';
import 'package:deckhand/core/device/site_view.dart';
import 'package:deckhand/features/applications/widgets/site_preview.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  appTest('overview shows what it is, where it is and its latest deployment', appPath('appstorefront'), (
    tester,
    t,
  ) async {
    expect(find.text('storefront'), findsWidgets);
    expect(find.textContaining('Online shop'), findsWidgets);
    expect(find.text(' / production'), findsOneWidget);
    expect(find.text('acme-example/storefront'), findsOneWidget);
    expect(find.text('Deploy'), findsOneWidget);
    expect(find.text('Stop'), findsOneWidget);
    expect(find.text('Latest deployment'), findsOneWidget);
    expect(find.text('shop.example.com'), findsOneWidget);
    expect(find.widgetWithText(SummaryCard, 'Running'), findsOneWidget);
  });

  for (final (size, scale) in const [(Size(390, 844), 1.0), (Size(320, 640), 2.0)]) {
    appTest('the header shows the whole environment name at ${size.width} and $scale', appPath('appstorefront'), (
      tester,
      t,
    ) async {
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await settle(tester, rounds: 3);
      bool cut(String text) => tester
          .renderObject<RenderParagraph>(
            find.descendant(of: find.textContaining(text), matching: find.byType(RichText)),
          )
          .didExceedMaxLines;
      expect(cut(' / production'), false);
      if (scale == 1) expect(cut('  ·  Online shop'), false);
    });
  }

  testWidgets('a website that runs has a preview, and an app without a page has none', (tester) async {
    final seen = <Uri>[];
    debugLogos = {};
    debugTech = {'shop.example.com': 'nextjs'};
    debugSiteView = (page) {
      seen.add(page);
      return const Text('the page');
    };
    addTearDown(() {
      debugLogos = null;
      debugTech = {};
      debugSiteView = null;
    });
    final t = await AppTester.start(tester, appPath('appcheckout'));
    expect(find.byType(SitePreview), findsNothing);
    t.container.read(routerProvider).go(appPath('appstorefront'));
    await settle(tester);
    expect(find.text('the page'), findsOneWidget);
    expect(seen.first.toString(), 'https://shop.example.com');
    await t.close();
  });

  test('a preview stays on its own website, over https', () {
    final home = Uri.parse('https://shop.example.com');
    for (final (next, stays) in [
      ('https://shop.example.com/login', true),
      ('https://www.shop.example.com/', true),
      ('http://shop.example.com/', false),
      ('https://example.com/', false),
      ('https://shop.example.com.evil.test/', false),
      ('intent://shop.example.com', false),
    ]) {
      expect(staysOnSite(home, Uri.parse(next)), stays, reason: next);
    }
  });

  appTest('the buttons are words, and the menu has the rest', appPath('appstorefront'), (tester, t) async {
    final bar = tester.widget<ActionBar>(find.byType(ActionBar));
    expect(
      [for (final b in bar.buttons) (b.label, b.kind, b.icon)],
      [('Deploy', ButtonKind.primary, null), ('Restart', ButtonKind.normal, null), ('Stop', ButtonKind.danger, null)],
    );
    await t.tap(find.byTooltip('More actions'));
    final menu = find.byType(SheetBody);
    expect(find.descendant(of: menu, matching: find.text('Open in the browser')), findsOneWidget);
    expect(find.descendant(of: menu, matching: find.text('Stop')), findsNothing);
  });

  appTest('the details have no tabs, and every section opens on a page of its own', appPath('appstorefront'), (
    tester,
    t,
  ) async {
    expect(find.byType(AppTabs), findsNothing);
    expect(find.text('Details'), findsOneWidget);
    Future<void> check(String section, String text) async {
      expect(find.text("Couldn't load this"), findsNothing, reason: section);
      expect(find.textContaining(text), findsWidgets, reason: section);
      await t.tap(find.byType(BackButton));
      await settle(tester);
      expect(find.byType(ShortcutList), findsOneWidget, reason: section);
    }

    for (final (label, text) in [
      ('Logs', 'storefront'),
      ('Deployments', 'History'),
      ('Environment variables', 'Environment variables'),
      ('Settings', 'Build & deploy'),
    ]) {
      await t.tap(find.descendant(of: find.byType(ShortcutList), matching: find.text(label)));
      await settle(tester);
      await check(label, text);
    }
    for (final (label, text) in [
      ('Containers and usage', 'Containers'),
      ('Storage', 'Storage'),
      ('Scheduled tasks', 'Scheduled tasks'),
      ('Previews', 'Preview #41'),
      ('Servers', 'Primary, network'),
      ('DNS', 'shop.example.com'),
      ('Security', 'Vulnerabilities'),
      ('Tags, move and delete', 'Delete'),
    ]) {
      await t.tap(find.descendant(of: find.byType(ShortcutList), matching: find.text('More')));
      await settle(tester);
      await t.tap(find.descendant(of: find.byType(SheetBody), matching: find.text(label)));
      await settle(tester);
      await check(label, text);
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
