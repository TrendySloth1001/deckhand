// ignore_for_file: invalid_use_of_visible_for_testing_member
/// Draws every page of the app, with made-up data, into build/tour/, one folder per look. Run it with:
///   flutter test tool/tour_test.dart
/// Any overflow or error while drawing fails it.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:deckhand/core/auth/app_lock.dart';
import 'package:deckhand/core/auth/session.dart';
import 'package:deckhand/core/device/logos.dart';
import 'package:deckhand/core/device/site_view.dart';
import 'package:deckhand/core/router.dart';
import 'package:deckhand/core/storage/prefs.dart';
import 'package:deckhand/core/storage/secure_store.dart';
import 'package:deckhand/core/theme/app_colors.dart';
import 'package:deckhand/core/theme/theme_controller.dart';
import 'package:flutter/material.dart' show ColoredBox;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/support/app.dart';
import 'mock/mock_coolify.dart';

const _app = 'appstorefront00000000000', _pg = 'dbshoppostgres0000000000', _svc = 'servicewiki0000000000000';
const _server = 'servermain00000000000000', _long = 'applong00000000000000000';

final pages = <String>[
  Routes.home,
  Routes.search,
  Routes.apps,
  Routes.projects,
  Routes.import,
  Routes.project('projectshop0000000000000'),
  Routes.project('projectempty000000000000'),
  Routes.environment('projectshop0000000000000', 'production'),
  Routes.newResource('projectshop0000000000000', 'production'),
  for (final t in [
    'overview',
    'deployments',
    'logs',
    'environment',
    'domains',
    'storage',
    'tasks',
    'previews',
    'settings',
    'manage',
  ])
    Routes.application(_app, tab: t),
  Routes.application(_long),
  for (final t in ['overview', 'logs', 'environment', 'backups', 'restore', 'storage', 'settings', 'manage'])
    Routes.database(_pg, tab: t),
  for (final t in ['overview', 'logs', 'environment', 'compose', 'storage', 'tasks', 'settings', 'manage'])
    Routes.service(_svc, tab: t),
  Routes.servers,
  for (final t in [
    'overview',
    'resources',
    'proxy',
    'cleanup',
    'sentinel',
    'drains',
    'registries',
    'tunnel',
    'destinations',
    'security',
    'settings',
    'manage',
  ])
    Routes.server(_server, tab: t),
  Routes.server('serveredge00000000000000'),
  Routes.activity,
  Routes.audit,
  Routes.vulnerabilities,
  Routes.terminal,
  '/terminal/$_server/setup',
  Routes.more,
  for (final s in [
    'ask',
    'ask/settings',
    'ask/controls',
    'ask/history',
    'ask/log',
    'appearance',
    'connections',
    'add-connection',
    'notifications',
    'team',
    'email',
    'instance',
    'about',
    'storages',
    'sources',
    'shared-variables',
    'tags',
    'integration-tokens',
    'secret-managers',
    'dns',
    'private-keys',
    'cloud-tokens',
    'cloud-init',
    'destinations',
  ])
    Routes.settings(s),
];

void main() {
  final variants = <String, ({Size size, double text, Brightness b, ThemeChoice theme})>{
    'light': (size: const Size(390, 1100), text: 1, b: Brightness.light, theme: const ThemeChoice()),
    'dark': (
      size: const Size(390, 1100),
      text: 1,
      b: Brightness.dark,
      theme: const ThemeChoice(accentId: 'amber', surface: SurfaceStyle.tinted),
    ),
    'black': (
      size: const Size(390, 1100),
      text: 1,
      b: Brightness.dark,
      theme: const ThemeChoice(accentId: 'blue', surface: SurfaceStyle.black),
    ),
    'large-text': (
      size: const Size(320, 1100),
      text: 2,
      b: Brightness.light,
      theme: const ThemeChoice(accentId: 'teal'),
    ),
    'larger-round': (
      size: const Size(360, 1100),
      text: 1.35,
      b: Brightness.light,
      theme: const ThemeChoice(
        accentId: 'cyan',
        surface: SurfaceStyle.cool,
        font: AppFont.figtree,
        corners: Corners.round,
        spacing: Spacing.roomy,
      ),
    ),
    'console': (
      size: const Size(390, 1100),
      text: 1,
      b: Brightness.dark,
      theme: const ThemeChoice(
        accentId: 'green',
        surface: SurfaceStyle.black,
        font: AppFont.plex,
        codeFont: CodeFont.jetbrains,
        corners: Corners.square,
        spacing: Spacing.compact,
        strong: true,
      ),
    ),
    'tablet': (size: const Size(1100, 800), text: 1, b: Brightness.light, theme: const ThemeChoice(accentId: 'rose')),
  };
  final only = Platform.environment['TOUR'];
  for (final MapEntry(key: name, value: v) in variants.entries) {
    if (only != null && only != name) continue;
    testApp(name, (tester) async {
      await tester.runAsync(_icons);
      debugLogos = {
        'shop.example.com': _logo('#0F766E', '<path d="M20 26h24l-3 20H23z" fill="#fff"/><path d="M26 26a6 6 0 0 1 12 0" stroke="#fff" stroke-width="3" fill="none"/>'),
        'checkout.example.com': _logo('#1D4ED8', '<rect x="16" y="22" width="32" height="21" rx="4" fill="#fff"/><path d="M16 29h32" stroke="#1D4ED8" stroke-width="4"/>'),
        'news.example.com': _logo('#C2410C', '<path d="M16 22h32v22H16z" fill="#fff"/><path d="M16 22l16 12 16-12" stroke="#C2410C" stroke-width="3" fill="none"/>'),
      };
      for (final (brand, color) in const [('postgresql', '#336791'), ('redis', '#D82C20'), ('mysql', '#00758F')]) {
        debugLogos![brand] = _logo(color, '<circle cx="32" cy="32" r="14" fill="#fff"/>');
      }
      debugTech = {'shop.example.com': 'nextjs', 'checkout.example.com': 'nodejs', 'guides.internal.example.com': 'astro'};
      debugSiteView = (_) => const ColoredBox(color: Color(0xFF0F766E));
      addTearDown(() {
        debugLogos = null;
        debugSiteView = null;
      });
      final mock = (await tester.runAsync(() => MockCoolify.start(speed: 50)))!;
      addTearDown(() => tester.runAsync(mock.stop));
      final app = await openApp(tester, mock, Routes.home, size: v.size, textScale: v.text, brightness: v.b);
      app.read(themeProvider.notifier).set(v.theme);
      final out = Directory('build/tour/$name')..createSync(recursive: true);
      Future<void> draw(String file) => tester.runAsync(() async {
        final view = tester.binding.renderViews.first;
        // ignore: invalid_use_of_protected_member
        final image = await (view.layer! as OffsetLayer).toImage(Offset.zero & v.size);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('${out.path}/$file.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
      for (final (i, page) in pages.indexed) {
        app.read(routerProvider).go(page);
        await settle(tester, rounds: 14);
        await draw('${i.toString().padLeft(2, '0')}${page.replaceAll(RegExp('[^a-zA-Z0-9]+'), '-').replaceAll(RegExp(r'0{3,}'), '')}');
        final problem = tester.takeException();
        if (problem != null) fail('$name $page: $problem');
      }
      app.updateOverrides([
        prefsProvider.overrideWithValue(app.read(prefsProvider)),
        secureStoreProvider.overrideWithValue(app.read(secureStoreProvider)),
        deviceAuthProvider.overrideWithValue(const _Stranger()),
      ]);
      app.read(appLockProvider.notifier).lock();
      await settle(tester, rounds: 14);
      await draw('lock');
      await tester.runAsync(() => app.read(sessionProvider.notifier).signOut('test'));
      await settle(tester, rounds: 14);
      await draw('sign-in');
      await tester.ensureVisible(find.text('How to get a token'));
      await tester.tap(find.text('How to get a token'));
      await settle(tester, rounds: 14);
      await draw('token-help');
      expect(tester.takeException(), isNull);
    });
  }
}

Future<void> _icons() async {
  final fonts = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final f in fonts.cast<Map<String, dynamic>>()) {
    final l = FontLoader(f['family'] as String);
    for (final file in (f['fonts'] as List).cast<Map<String, dynamic>>()) {
      l.addFont(rootBundle.load(file['asset'] as String));
    }
    await l.load();
  }
}

Logo _logo(String color, String shape) => Logo(
  utf8.encode('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><path d="M0 0h64v64H0z" fill="$color"/>$shape</svg>'),
  fills: true,
);

/// Keeps the lock page on the screen.
class _Stranger implements DeviceAuth {
  const _Stranger();
  @override
  Future<bool> available() async => true;
  @override
  Future<bool> confirm(String reason) async => false;
}
