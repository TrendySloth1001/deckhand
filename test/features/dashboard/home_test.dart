import 'package:deckhand/core/router.dart';
import 'package:deckhand/core/ssh/ssh.dart';
import 'package:deckhand/features/dashboard/data/attention.dart';
import 'package:deckhand/features/dashboard/data/deployments.dart';
import 'package:deckhand/features/dashboard/data/overview.dart';
import 'package:deckhand/features/dashboard/widgets/server_rows.dart';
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
    expect(find.text('Needs attention'), findsOneWidget);
    expect(find.text('Server: not reachable'), findsOneWidget);
    expect(find.text('Application: unhealthy'), findsOneWidget);
    expect(find.text('Application: keeps crashing and restarting'), findsOneWidget);
    expect(find.text('Service: degraded'), findsOneWidget);
    expect(find.textContaining('Deployment failed'), findsOneWidget);
    expect(find.text('1 resource needs a security update now.'), findsOneWidget);
    expect(find.text('Online shop'), findsOneWidget);
    expect(find.text('Recent deployments'), findsOneWidget);
    expect(find.text('All good'), findsNothing);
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
    expect(find.text('All good'), findsNothing);
  });

  testApp('a server row shows live usage only when SSH is set up', (tester) async {
    const server = ServerSummary(uuid: 's', name: 'one', status: ResourceStatus('Ready', Tone.success), ok: true);
    Future<void> show(bool ready) => tester.pumpWidget(
      ProviderScope(
        key: ValueKey(ready),
        overrides: [
          sshReadyProvider.overrideWith((ref, _) async => ready),
          usageProvider.overrideWith(
            (ref, _) => Stream.value(
              UsageHistory(samples: [ServerUsage(at: DateTime(2027), cpuPercent: 42, memUsed: 1, memTotal: 2)]),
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
