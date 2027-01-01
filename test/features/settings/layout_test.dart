import 'package:deckhand/core/auth/session.dart';
import 'package:deckhand/core/router.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app.dart';
import 'support.dart';

/// Every page of this section draws without overflow, however narrow, large or dark.
void main() {
  const pages = {
    '/more': 'Keys & Tokens',
    '/more/appearance': 'Home screen',
    '/more/connections': 'On this phone',
    '/more/notifications': 'Pushover',
    '/more/notifications/email': 'Notification events',
    '/more/notifications/telegram': 'Forum topics',
    '/more/notifications/discord': 'Mention @here',
    '/more/team': 'Example Owner',
    '/more/email': 'Encryption',
    '/more/instance': 'MCP server',
    '/more/about': 'Open source licences',
  };
  for (final shape in shapes) {
    appTest('pages at ${shape.$1.width.round()} wide', (tester) async {
      final (app, _) = await start(tester, '/more', shape: shape);
      for (final MapEntry(key: page, value: text) in pages.entries) {
        app.read(routerProvider).go(page);
        await settle(tester);
        await scrollThrough(tester);
        expect(tester.takeException(), isNull, reason: page);
        expect(find.byType(ErrorState), findsNothing, reason: page);
        expect(find.text(text, skipOffstage: false), findsWidgets, reason: page);
      }
    });

    appTest('sheets at ${shape.$1.width.round()} wide', (tester) async {
      await start(tester, '/more/notifications/telegram', shape: shape);
      await tap(tester, inSection('Notification events', button('Edit')));
      expect(find.byType(AppSwitchRow), findsWidgets);
      await tap(tester, find.byTooltip('Close'));
      await start(tester, '/more/appearance', shape: shape);
      for (final part in ['Colours', 'Text', 'Layout', 'Terminal', 'Home screen']) {
        await editPart(tester, part);
        expect(tester.takeException(), isNull, reason: part);
        await tap(tester, button('Save'));
      }
      await start(tester, '/more/appearance', shape: shape);
      await editPart(tester, 'Colours');
      await tap(tester, find.text('Custom'));
      expect(find.text('Saturation'), findsOneWidget);
      await tap(tester, button('Save'));
      await start(tester, '/more/connections', shape: shape);
      await tap(tester, find.text('Test Coolify').last);
      await tap(tester, find.text('Sign out'));
      expect(button('Sign out'), findsOneWidget);
    });
  }

  appTest('a very long name fits', (tester) async {
    final (app, _) = await start(tester, '/more', shape: shapes.first);
    await tester.runAsync(
      () => app.read(sessionProvider.notifier).rename('test', 'A very long name for a Coolify ' * 6),
    );
    await settle(tester);
    for (final page in ['/more', '/more/connections', '/more/about']) {
      app.read(routerProvider).go(page);
      await settle(tester);
      expect(tester.takeException(), isNull);
    }
  });
}
