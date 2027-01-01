import 'package:deckhand/core/api/providers.dart';
import 'package:deckhand/core/router.dart';
import 'package:deckhand/core/ssh/ssh.dart';
import 'package:deckhand/core/theme/app_colors.dart';
import 'package:deckhand/features/servers/data/server.dart';
import 'package:deckhand/features/servers/widgets/host_key.dart';
import 'package:deckhand/features/servers/widgets/usage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'support.dart';

final _pages = [
  Routes.servers,
  '/servers/new/hetzner',
  '/servers/new/digitalocean',
  '/servers/new/vultr',
  '/servers/new/hostinger',
  for (final t in tabs) Routes.server(mainServer, tab: t),
  Routes.server(edgeServer),
  Routes.server(edgeServer, tab: 'registries'),
  for (final s in const ['private-keys', 'cloud-tokens', 'cloud-init', 'destinations']) Routes.settings(s),
  '/more/private-keys/${'keyedge'.padRight(24, '0')}',
  '/more/cloud-init/${'cloudinitbasic'.padRight(24, '0')}',
  '/more/destinations/${'destinationmain'.padRight(24, '0')}',
];

void main() {
  for (final (name, size, scale, brightness) in const [
    ('small with large text', Size(320, 640), 2.0, Brightness.light),
    ('phone in the dark', Size(390, 844), 1.0, Brightness.dark),
    ('tablet', Size(1200, 900), 1.0, Brightness.light),
  ]) {
    appTest('every page fits: $name', Routes.servers, size: size, textScale: scale, brightness: brightness, (
      tester,
      app,
    ) async {
      final tokens = await tester.askList(app, '/cloud-tokens');
      for (final page in [..._pages, '/more/cloud-tokens/${tokens.first['uuid']}']) {
        await tester.go(app, page);
        expect(tester.takeException(), isNull, reason: page);
        expect(find.text("Couldn't load this"), findsNothing, reason: page);
        expect(find.text('Not found'), findsNothing, reason: page);
        expect(find.bySemanticsLabel('Loading'), findsNothing, reason: page);
      }
    });
  }

  appTest('long names and sheets fit a small screen', Routes.servers, size: const Size(320, 640), textScale: 2, (
    tester,
    app,
  ) async {
    final name = 'a-very-long-server-name-${'without-any-space-' * 6}end';
    await tester.runAsync(() => app.read(apiProvider).patch('/servers/$mainServer', body: {'name': name}));
    for (final (page, buttons) in [
      (Routes.servers, [find.byTooltip('New server'), find.text('IP address or domain')]),
      (Routes.server(mainServer, tab: 'cleanup'), [find.text('Run now')]),
      (Routes.server(mainServer, tab: 'manage'), [find.text('Delete server')]),
      (Routes.server(mainServer, tab: 'proxy'), [find.text('Switch proxy'), find.text('Caddy')]),
      (Routes.server(mainServer, tab: 'registries'), [find.text('registry.example.com')]),
      (Routes.settings('private-keys'), [find.byTooltip('New private key'), find.text('Add a key you have')]),
    ]) {
      await tester.go(app, page);
      for (final b in buttons) {
        await tester.hit(b);
        expect(tester.takeException(), isNull, reason: page);
      }
      await tester.hit(find.byTooltip('Close'));
      expect(find.byTooltip('Close'), findsNothing, reason: page);
    }
  });

  testWidgets('live usage is drawn when SSH is set up', (tester) async {
    final usage = UsageHistory(
      samples: [
        for (var i = 0; i < 5; i++)
          ServerUsage(
            at: DateTime(2027).add(Duration(seconds: i * 5)),
            cpuPercent: 10.0 + i,
            memUsed: 2 << 30,
            memTotal: 4 << 30,
            diskUsed: 76 << 30,
            diskTotal: 100 << 30,
            load1: 0.5,
            netIn: 2048,
            netOut: 1024.0 * i,
            uptime: const Duration(days: 3),
          ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sshReadyProvider.overrideWith((ref, _) async => true),
          usageProvider.overrideWith((ref, _) => Stream.value(usage)),
        ],
        child: MaterialApp(
          theme: buildTheme(AppColors.from(accent: accents.first.color, brightness: Brightness.light)),
          home: const MediaQuery(
            data: MediaQueryData(size: Size(320, 640), textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(width: 320, child: Column(children: [UsageSection('x'), UsageLine('x')])),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2.0 GB of 4.0 GB'), findsOneWidget);
    expect(find.text('Load 0.50 · up 3 days'), findsOneWidget);
    expect(find.text('CPU 14% · Memory 50% · Disk 76%'), findsOneWidget);
  });

  for (final (pending, button) in const [('ssh-ed25519 NEW', 'Trust the new key'), (null, 'Reset the host key')]) {
    testWidgets('a changed host key offers: $button', (tester) async {
      final server = Server.fromJson({
        'uuid': 'x',
        'settings': {
          'ssh_host_key_fingerprints': ['SHA256:old'],
          'ssh_host_key_pending_fingerprints': ['SHA256:new'],
          'ssh_host_key_pending': pending,
        },
      });
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildTheme(AppColors.from(accent: accents.first.color, brightness: Brightness.light)),
            home: Scaffold(body: SingleChildScrollView(child: HostKeySection(server))),
          ),
        ),
      );
      expect(find.textContaining('SHA256:new'), findsOneWidget);
      expect(find.text(button), findsOneWidget);
    });
  }
}
