import 'dart:convert';

import 'package:deckhand/core/auth/app_lock.dart';
import 'package:deckhand/core/auth/session.dart';
import 'package:deckhand/core/router.dart';
import 'package:deckhand/core/ssh/old_keys.dart';
import 'package:deckhand/core/ssh/phone_key.dart';
import 'package:deckhand/core/ssh/ssh.dart';
import 'package:deckhand/core/ssh/ssh_connector.dart';
import 'package:deckhand/core/ssh/ssh_setup.dart';
import 'package:deckhand/core/storage/secure_store.dart';
import 'package:deckhand/core/storage/home_layout.dart';
import 'package:deckhand/core/theme/theme_controller.dart';
import 'package:deckhand/features/settings/widgets/looks.dart';
import 'package:deckhand/features/settings/widgets/color_picker.dart';
import 'package:deckhand/features/settings/widgets/color_slider.dart';
import 'package:deckhand/features/settings/widgets/rows.dart';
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
      ('Team and members', 'General'),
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

  appTest('every row of the hub opens a page with the same name', (tester) async {
    final (app, _) = await start(tester, Routes.more, shape: (const Size(390, 4000), 1, Brightness.light));
    final rows = [for (final r in tester.widgetList<AppRow>(find.byType(AppRow))) r.title];
    expect(rows, hasLength(23));
    for (final row in rows.skip(1)) {
      await tap(tester, find.text(row), rounds: 4);
      expect(app.read(routerProvider).state.uri.path, isNot(Routes.more), reason: row);
      expect(tester.widget<AppPage>(find.byType(AppPage).last).title, row);
      app.read(routerProvider).go(Routes.more);
      await settle(tester, rounds: 3);
    }
  });

  group('appearance', () {
    appTest('is rows first, shows a choice in the form, and keeps it on Save', (tester) async {
      final (app, _) = await start(tester, '/more/appearance');
      expect(find.byType(ChoiceRow), findsNothing);
      expect(find.byType(AppSegmented<ThemeMode>), findsNothing);
      final before = app.read(themeProvider);
      Future<void> choose() async {
        await editPart(tester, 'Colours');
        await tap(tester, find.text('Dark'));
        await tap(tester, find.text('Teal'));
        await tap(tester, find.text('Black'));
        final c = tester.element(find.text('Example app').last).c;
        expect((c.dark, c.app), (true, Colors.black));
        expect(app.read(themeProvider), same(before));
      }

      await choose();
      await tap(tester, button('Cancel'));
      expect(app.read(themeProvider), same(before));
      await choose();
      await tap(tester, button('Save'));
      expect(find.text('Teal'), findsWidgets);
      expect(tester.element(find.byType(AppSection).first).c.app, Colors.black);
      app.invalidate(themeProvider);
      final kept = app.read(themeProvider);
      expect((kept.mode, kept.accentId, kept.surface), (ThemeMode.dark, 'teal', SurfaceStyle.black));
    });

    appTest('a custom colour by hex and by slider', (tester) async {
      final (app, _) = await start(tester, '/more/appearance');
      await editPart(tester, 'Colours');
      await tap(tester, find.text('Custom'));
      await type(tester, 'Hex', 'nonsense');
      expect(find.textContaining('Use six digits'), findsOneWidget);
      await type(tester, 'Hex', '#2563eb');
      expect(tester.element(find.text('Example app').last).c.accent, const Color(0xFF2563EB));
      // All the way left is hue 0: red.
      final hue = find.widgetWithText(ColorSlider, 'Hue');
      await tester.ensureVisible(hue);
      await tester.pump();
      await tester.tapAt(tester.getBottomLeft(hue) + const Offset(2, -20));
      await settle(tester, rounds: 3);
      await tap(tester, button('Save'));
      final red = app.read(themeProvider).accent;
      expect(HSVColor.fromColor(red).hue, 0);
      expect(find.text('Custom ${hexOf(red)}'), findsOneWidget);
    });

    appTest('fonts, size, corners and spacing reach the whole app, and are kept', (tester) async {
      final (app, _) = await start(tester, '/more/appearance');
      await editPart(tester, 'Text');
      await tap(tester, find.text('Inter'));
      await tap(tester, find.text('JetBrains Mono'));
      await tester.drag(find.byType(Slider), const Offset(400, 0));
      await settle(tester, rounds: 3);
      await tap(tester, button('Save'));
      await editPart(tester, 'Layout');
      await tap(tester, find.text('Compact'));
      await tap(tester, find.text('Square'));
      await tap(tester, find.text('Less motion'));
      await tap(tester, button('Save'));
      app.read(routerProvider).go(Routes.home);
      await settle(tester);
      final context = tester.element(find.byType(AppPage).last);
      expect((context.t.body.fontFamily, context.t.code.fontFamily), ('Inter', 'JetBrainsMono'));
      expect(MediaQuery.textScalerOf(context).scale(10), closeTo(13.5, 0.01));
      expect(MediaQuery.disableAnimationsOf(context), isTrue);
      expect((context.look.round(10), context.look.height(52)), (BorderRadius.zero, 44));
      final before = app.read(themeProvider);
      app.invalidate(themeProvider);
      expect(app.read(themeProvider), before);
    });

    appTest('a ready-made look is shown first, and Reset undoes it', (tester) async {
      final (app, _) = await start(tester, '/more/appearance');
      expect(find.byTooltip('Reset'), findsNothing);
      await tap(tester, find.text('Midnight'));
      expect(app.read(themeProvider), const ThemeChoice());
      await tap(tester, button('Use this look'));
      expect(app.read(themeProvider).surface, SurfaceStyle.black);
      await tap(tester, find.byTooltip('Reset'));
      await tap(tester, button('Reset'));
      expect(app.read(themeProvider), const ThemeChoice());
    });

    appTest('home shows what was chosen, in that order', (tester) async {
      final (app, _) = await start(tester, '/more/appearance');
      await editPart(tester, 'Home screen');
      await tap(tester, find.text('Projects').last);
      await tap(tester, find.byTooltip('Move Servers up'));
      await tap(tester, button('Save'));
      app.invalidate(homeLayoutProvider);
      expect(app.read(homeLayoutProvider).shown, [HomePart.servers, HomePart.apps, HomePart.recent]);
      app.read(routerProvider).go(Routes.home);
      await settle(tester);
      // What is below the screen isn't built yet.
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
      await settle(tester, rounds: 3);
      final servers = tester.getTopLeft(find.text('Servers').last).dy,
          apps = tester.getTopLeft(find.text('See all').first).dy;
      expect(servers, lessThan(apps));
    });

    test('every ready-made look can be read', () {
      for (final (name, _, look) in looks) {
        for (final b in Brightness.values) {
          final c = AppColors.from(accent: look.accent, brightness: b, surface: look.surface, strong: look.strong);
          for (final on in [c.app, c.card, c.well, c.raised]) {
            expect(contrast(c.fgFaint, on), greaterThanOrEqualTo(4.5), reason: '$name $b');
          }
        }
      }
    });

    test('every set of terminal colours can be read', () {
      for (final t in TerminalColors.values.skip(1)) {
        expect(t.colors, hasLength(9));
        expect(contrast(t.colors[1], t.colors[0]), greaterThanOrEqualTo(4.5), reason: t.label);
        for (final c in t.colors.skip(2)) {
          expect(contrast(c, t.colors[0]), greaterThanOrEqualTo(2.5), reason: '${t.label} $c');
        }
      }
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

  appTest('signing out names the servers that still allow the SSH key', (tester) async {
    final (app, _) = await start(tester, '/more/connections');
    Future<void> ask() async {
      await tap(tester, find.text('Test Coolify').last);
      await tap(tester, find.text('Sign out'));
    }

    await ask();
    expect(find.textContaining('SSH key'), findsNothing);
    await tap(tester, button('Cancel'));
    await tester.runAsync(() => app.read(phoneKeysProvider).loadOrCreate());
    final setup = SshSetup(
      target: const SshTarget(serverUuid: 'box', host: 'box.example.com', port: 22, user: 'me'),
      hostKey: const HostKey(type: 'ssh-ed25519', fingerprint: 'SHA256:FAKE'),
      trustedAt: DateTime(2027),
    );
    await app.read(secureStoreProvider).write('${SshSetupController.storagePrefix}test.box', setup.encode());
    await ask();
    expect(find.textContaining("go on allowing this phone's SSH key: ${setup.place}"), findsOneWidget);
    await tap(tester, button('Sign out'));
    expect(app.read(sessionProvider).value!.connections, isEmpty);
    expect(app.read(oldKeysProvider).value!.single.places, [setup.place]);
  });

  appTest('old SSH access is listed under Connections until it is removed', (tester) async {
    final (app, _) = await start(tester, '/more/connections');
    expect(find.text('Old SSH access'), findsNothing);
    final old = [
      {
        'key': 'ssh-ed25519 ${'A' * 68}',
        'places': ['me@box.example.com'],
      },
    ];
    await app.read(secureStoreProvider).write(OldKeys.storageKey, jsonEncode(old));
    app.invalidate(oldKeysProvider);
    await settle(tester);
    await tap(tester, button('How to remove it'));
    expect(find.text('me@box.example.com'), findsOneWidget);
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
