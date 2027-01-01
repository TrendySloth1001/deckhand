import 'package:deckhand/core/auth/app_lock.dart';
import 'package:deckhand/core/router.dart';
import 'package:deckhand/core/theme/theme_controller.dart';
import 'package:deckhand/features/settings/widgets/color_picker.dart';
import 'package:deckhand/features/settings/widgets/color_slider.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../../tool/mock/mock_coolify.dart';
import '../../support/app.dart';
import 'support.dart';

void main() {
  appTest('the hub shows the connection and opens its pages', (tester) async {
    final (app, mock) = await start(tester, Routes.more);
    expect(find.text('Test Coolify'), findsOneWidget);
    expect(find.textContaining(mock.url), findsOneWidget);
    for (final (row, page) in [
      ('Team and members', 'Team'),
      ('API and MCP', 'MCP server'),
      ('Appearance', 'Accent colour'),
      ('About', 'Open source licences'),
      ('Audit log', 'Audit log'),
    ]) {
      await tap(tester, find.text(row));
      expect(find.text(page), findsWidgets);
      app.read(routerProvider).go(Routes.more);
      await settle(tester, rounds: 3);
    }
  });

  appTest('every row of the hub leads to a page', (tester) async {
    final (app, _) = await start(tester, Routes.more, shape: (const Size(390, 4000), 1, Brightness.light));
    final rows = [for (final r in tester.widgetList<AppRow>(find.byType(AppRow))) r.title];
    expect(rows, hasLength(22));
    for (final row in rows.skip(1)) {
      await tap(tester, find.text(row), rounds: 4);
      expect(app.read(routerProvider).state.uri.path, isNot(Routes.more), reason: row);
      expect(find.text('This page is not here'), findsNothing, reason: row);
      app.read(routerProvider).go(Routes.more);
      await settle(tester, rounds: 3);
    }
  });

  group('appearance', () {
    appTest('applies at once and is kept', (tester) async {
      final (app, _) = await start(tester, '/more/appearance');
      await tap(tester, find.text('Dark'));
      await tap(tester, find.text('Teal'));
      await tap(tester, find.text('Black'));
      final c = tester.element(find.text('Surfaces')).c;
      expect(c.dark, true);
      expect(c.app, Colors.black);
      app.invalidate(themeProvider);
      final kept = app.read(themeProvider);
      expect((kept.mode, kept.accentId, kept.surface), (ThemeMode.dark, 'teal', SurfaceStyle.black));
    });

    appTest('a custom colour by hex and by slider', (tester) async {
      final (app, _) = await start(tester, '/more/appearance');
      await tap(tester, find.text('Custom'));
      await type(tester, 'Hex', 'nonsense');
      expect(find.textContaining('Use six digits'), findsOneWidget);
      await type(tester, 'Hex', '#2563eb');
      expect(app.read(themeProvider).accent, const Color(0xFF2563EB));
      // All the way left is hue 0: red.
      final hue = find.widgetWithText(ColorSlider, 'Hue');
      await tester.tapAt(tester.getBottomLeft(hue) + const Offset(2, -20));
      await settle(tester, rounds: 3);
      final red = app.read(themeProvider).accent;
      expect(HSVColor.fromColor(red).hue, 0);
      expect(find.text(hexOf(red)), findsOneWidget);
      await tap(tester, button('Done'));
      expect(find.text('Custom ${hexOf(red)}'), findsOneWidget);
    });

    test('hex colours', () {
      expect(colorFromHex('#6b16ED'), const Color(0xFF6B16ED));
      expect(colorFromHex('6b16e'), null);
      expect(hexOf(const Color(0xFF00000A)), '#00000A');
    });
  });

  group('team', () {
    appTest('shows the team and its members, and saves a setting', (tester) async {
      final (_, mock) = await start(tester, '/more/team');
      expect(find.text('owner@example.com'), findsOneWidget);
      expect(find.text('3 members · 1 without two-step login'), findsOneWidget);
      await tap(tester, button('Edit'));
      await tap(tester, find.text('Build on the deployment server').last);
      await tap(tester, find.text('Fail the deployment'));
      await tap(tester, button('Save'));
      final team = await call(tester, mock, '/team') as Map;
      expect(team['is_build_server_fallback_enabled'], false);
      expect(team['scan_images_on_new_servers'], false);
      expect(find.text('Fail the deployment'), findsOneWidget);
    });
  });

  group('instance email', () {
    appTest('shows and saves', (tester) async {
      final (_, mock) = await start(tester, '/more/email');
      expect(find.text('smtp.example.com'), findsOneWidget);
      expect(find.textContaining('FAKE-smtp'), findsNothing);
      await tap(tester, button('Edit'));
      await type(tester, 'Port', '465');
      await tap(tester, button('Save'));
      final saved = await call(tester, mock, '/settings/email') as Map;
      expect(saved['smtp_port'], 465);
      expect(saved['smtp_password'], 'FAKE-smtp-password');
    });

    appTest('choosing no provider turns both off', (tester) async {
      final (_, mock) = await start(tester, '/more/email');
      await tap(tester, button('Edit'));
      await tap(tester, find.text('SMTP server').last);
      await tap(tester, find.text('None').last);
      await tap(tester, button('Save'));
      final saved = await call(tester, mock, '/settings/email') as Map;
      expect((saved['smtp_enabled'], saved['resend_enabled']), (false, false));
      expect(find.text('Host'), findsNothing);
    });

    appTest('needs write:sensitive to save', (tester) async {
      final (_, mock) = await start(tester, '/more/email', token: MockCoolify.deployToken);
      await tap(tester, button('Edit'));
      await type(tester, 'Port', '465');
      await tap(tester, button('Save'));
      expect(button('Save'), findsOneWidget);
      expect((await call(tester, mock, '/settings/email') as Map)['smtp_port'], 587);
    });
  });

  group('API and MCP', () {
    appTest('the MCP server asks first', (tester) async {
      await start(tester, '/more/instance');
      await tap(tester, button('Turn on'));
      await tap(tester, button('Turn on').last);
      expect(find.text('MCP server is on'), findsOneWidget);
    });

    appTest('the API turns off only once the name is typed', (tester) async {
      final (_, mock) = await start(tester, '/more/instance');
      await tap(tester, button('Turn off the API'));
      final confirm = button('Turn off').last;
      expect(tester.widget<AppButton>(confirm).onPressed, null);
      await tester.enterText(find.byType(TextField), 'Test Coolify');
      await tester.pump();
      await tap(tester, confirm);
      expect(find.textContaining('The API is off'), findsOneWidget);
      final answer = await call(tester, mock, '/team') as Map;
      expect(answer.containsKey('name'), false);
    });
  });

  group('about', () {
    appTest('versions, licences and website links', (tester) async {
      final links = catchLinks(tester);
      final (_, mock) = await start(tester, '/more/about');
      expect(find.text('1.2.3 (4)'), findsOneWidget);
      expect(find.text('4.1.2'), findsOneWidget);
      expect(find.textContaining('unofficial'), findsOneWidget);
      await tap(tester, find.text('API tokens'));
      await tap(tester, find.text('Updates'));
      expect(links, ['${mock.url}/security/api-tokens', '${mock.url}/settings/updates']);
      await tap(tester, find.text('Open source licences'));
      expect(find.byType(LicensePage), findsOneWidget);
    });
  });

  appTest('Lock now locks', (tester) async {
    final (app, _) = await start(tester, '/more/connections');
    final seen = <AppLockState>[];
    app.listen(appLockProvider, (_, s) => seen.add(s));
    await tap(tester, button('Lock now'));
    // The test's phone unlocks by itself.
    expect(seen, [AppLockState.locked, AppLockState.unlocked]);
    expect(GoRouter.of(tester.element(find.text('App lock'))).state.uri.path, '/more/connections');
  });
}
