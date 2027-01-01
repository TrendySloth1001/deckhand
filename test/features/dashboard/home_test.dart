import 'package:deckhand/core/router.dart';
import 'package:deckhand/core/ssh/ssh.dart';
import 'package:deckhand/features/dashboard/data/attention.dart';
import 'package:deckhand/features/dashboard/data/deployments.dart';
import 'package:deckhand/features/dashboard/data/overview.dart';
import 'package:deckhand/features/dashboard/widgets/server_rows.dart';
import 'package:deckhand/features/shared_resource/shared_resource.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app.dart';
import 'support.dart';

void main() {
  testApp('home shows trouble first, then servers, projects and deployments', (tester) async {
    final mock = await startMock(tester);
    await openApp(tester, mock, Routes.home, size: const Size(390, 3000));
    expect(find.text('Test Coolify'), findsOneWidget);
    expect(find.textContaining('apps are running'), findsOneWidget);
    expect(find.textContaining('need attention'), findsOneWidget);
    expect(find.text('Server: not reachable'), findsOneWidget);
    expect(find.text('Application: unhealthy'), findsOneWidget);
    expect(find.text('Application: keeps crashing and restarting'), findsOneWidget);
    expect(find.text('Service: degraded'), findsOneWidget);
    await tapAndSettle(tester, find.text('Show 2 more'));
    expect(find.textContaining('Deployment failed'), findsOneWidget);
    expect(find.text('1 resource needs a security update now.'), findsOneWidget);
    expect(find.text('Online shop'), findsOneWidget);
    expect(find.text('Recent deployments'), findsOneWidget);
    expect(find.text('Nothing needs your attention'), findsNothing);
  });

  testApp('an app added to Home stays there, opens its menu when held, and can be taken off', (tester) async {
    final mock = await startMock(tester);
    final app = await openApp(tester, mock, Routes.apps, size: const Size(390, 3000));
    expect(find.text('Online shop'), findsOneWidget);
    await tester.longPress(find.text('storefront'));
    await settle(tester);
    await tapAndSettle(tester, find.text('Add to Home'));
    app.read(routerProvider).go(Routes.home);
    await settle(tester);
    final section = find.widgetWithText(AppSection, 'Favourites');
    expect(find.descendant(of: section, matching: find.text('storefront')), findsOneWidget);
    await tester.longPress(find.descendant(of: section, matching: find.text('storefront')));
    await settle(tester);
    expect(find.text('Redeploy'), findsOneWidget);
    await tapAndSettle(tester, find.text('Take off Home'));
    expect(section, findsNothing);
  });

  testApp('all apps are on one page, found by project too', (tester) async {
    final mock = await startMock(tester);
    await openApp(tester, mock, Routes.apps, size: const Size(390, 3000));
    expect(find.text('storefront'), findsOneWidget);
    expect(find.text('shop-postgres'), findsNothing);
    await tester.enterText(find.byType(EditableText), 'online sh');
    await settle(tester);
    expect(find.text('storefront'), findsOneWidget);
    expect(find.text('Internal tools'), findsNothing);
    await tester.enterText(find.byType(EditableText), '');
    await settle(tester);
    await tapAndSettle(tester, find.byIcon(LucideIcons.listFilter));
    await tapAndSettle(tester, find.text('Databases').last);
    expect(find.text('shop-postgres'), findsOneWidget);
    expect(find.text('storefront'), findsNothing);
    await tapAndSettle(tester, find.text('Projects'));
    expect(find.text('Empty project'), findsOneWidget);
  });

  testApp('stopped apps are behind a button, and searching finds them too', (tester) async {
    final mock = await startMock(tester);
    await openApp(tester, mock, Routes.apps, size: const Size(390, 3000));
    expect(find.text('newsletter'), findsNothing);
    expect(find.text('guides'), findsNothing);
    // It crashes, which must stay in sight.
    expect(find.text('stock-importer'), findsOneWidget);
    await tapAndSettle(tester, find.textContaining(RegExp(r'^Show \d+ stopped$')));
    expect(find.text('newsletter'), findsOneWidget);
    await tapAndSettle(tester, find.text('Hide stopped'));
    expect(find.text('newsletter'), findsNothing);
    await tester.enterText(find.byType(EditableText), 'newsletter');
    await settle(tester);
    expect(find.widgetWithText(ResourceTile, 'newsletter'), findsOneWidget);
  });

  testApp('home shows a running deployment and can cancel it', (tester) async {
    final mock = await startMock(tester, speed: 0.01);
    final r = await ask(tester, mock, '/deploy', method: 'POST', body: {'uuid': id('appstorefront')});
    final uuid = r['deployments'][0]['deployment_uuid'] as String;
    await openApp(tester, mock, Routes.home, size: const Size(390, 3000));
    expect(find.text('Deploying now'), findsOneWidget);
    await tapAndSettle(tester, find.byTooltip('Cancel deployment of storefront'));
    await tapAndSettle(tester, find.text('Cancel deployment'));
    expect((await ask(tester, mock, '/deployments/$uuid'))['status'], 'cancelled-by-user');
    expect(find.text('Deploying now'), findsNothing);
  });

  testApp('home says so when Coolify does not answer', (tester) async {
    final mock = await startMock(tester);
    await openApp(tester, mock, Routes.home, token: 'wrong');
    expect(find.text('Sign in again'), findsWidgets);
    expect(find.textContaining('running'), findsNothing);
  });

  testApp('a server row shows live usage only when SSH is set up', (tester) async {
    const gb = 1024 * 1024 * 1024;
    const server = ServerSummary(
      uuid: 's',
      name: 'one',
      description: "This is the server where Coolify is running on. Don't delete this!",
      status: ResourceStatus('Ready', Tone.success),
      ok: true,
    );
    Future<void> show(bool ready) => tester.pumpWidget(
      ProviderScope(
        key: ValueKey(ready),
        overrides: [
          sshReadyProvider.overrideWith((ref, _) async => ready),
          usageProvider.overrideWith(
            (ref, _) => Stream.value(
              UsageHistory(
                samples: [
                  ServerUsage(
                    at: DateTime(2027),
                    cpuPercent: 42,
                    memUsed: 31 * gb,
                    memTotal: 62 * gb,
                    uptime: const Duration(days: 12),
                  ),
                ],
              ),
            ),
          ),
        ],
        child: MaterialApp(
          theme: buildTheme(AppColors.from(accent: accents.first.color, brightness: Brightness.light)),
          home: const Scaffold(body: ServerRow(server)),
        ),
      ),
    );
    await show(false);
    await tester.pumpAndSettle();
    expect(find.text('CPU'), findsNothing);
    await show(true);
    await tester.pumpAndSettle();
    expect(find.text('42%'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('31 of 62 GB'), findsOneWidget);
    expect(find.text('Runs Coolify · up 12 days'), findsOneWidget);
    // Unknown is not zero.
    expect(find.text('–'), findsOneWidget);
  });

  test('a later deployment that worked clears a failed one, a cancelled one does not', () {
    final now = DateTime(2027, 1, 10);
    Deployment d(String app, String status, int hoursAgo) => Deployment(
      uuid: '$app$hoursAgo',
      appName: app,
      appUuid: app,
      status: status,
      createdAt: now.subtract(Duration(hours: hoursAgo)),
    );
    final items = findAttention(
      servers: const [],
      resources: const [],
      now: now,
      recent: [
        d('fixed', 'finished', 1),
        d('fixed', 'failed', 2),
        d('broken', 'cancelled-by-user', 1),
        d('broken', 'failed', 2),
        d('old', 'failed', 24 * 8),
      ],
    );
    expect(items.map((i) => i.title), ['broken']);
  });

  test('a stopped resource counts only when it had been crashing', () {
    ResourceSummary r(String name, {bool crashed = false, bool serverOk = true}) => ResourceSummary.fromJson({
      'uuid': name,
      'name': name,
      'type': 'application',
      'status': 'exited',
      'server_status': serverOk,
      'restart_count': crashed ? 3 : 0,
      'last_restart_type': crashed ? 'crash' : null,
    });
    final items = findAttention(
      servers: const [],
      recent: const [],
      resources: [r('on purpose'), r('crashed', crashed: true), r('server gone', crashed: true, serverOk: false)],
    );
    expect(items.map((i) => i.title), ['crashed']);
  });
}
