import 'package:deckhand/core/router.dart';
import 'package:deckhand/features/dashboard/data/deployment_history.dart';
import 'package:deckhand/features/dashboard/data/deployments.dart';
import 'package:deckhand/features/dashboard/widgets/deployment_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/mock/mock_coolify.dart';
import '../../support/app.dart';
import 'support.dart';

const tall = Size(390, 3000);

void main() {
  testApp('activity merges the history, filters it and loads older ones', (tester) async {
    final mock = await startMock(tester);
    final app = await openApp(tester, mock, Routes.activity, size: tall);
    List<Deployment> shown() => [
      for (final w in tester.widgetList<DeploymentRow>(find.byType(DeploymentRow))) w.deployment,
    ];
    final first = shown();
    expect(first, isNotEmpty);
    for (var i = 1; i < first.length; i++) {
      expect(first[i].createdAt!.isAfter(first[i - 1].createdAt!), isFalse);
    }
    await tapAndSettle(tester, find.text('Load older'));
    expect(shown().length, greaterThan(first.length));

    await choose(tester, 'Status', 'Failed');
    expect(shown(), isNotEmpty);
    expect(shown().every((d) => d.failed), isTrue);
    await choose(tester, 'Status', 'All statuses');

    await choose(tester, 'Application', 'storefront');
    while (find.text('Load older').evaluate().isNotEmpty) {
      await tapAndSettle(tester, find.text('Load older'));
    }
    final total = (await ask(tester, mock, '/deployments/applications/${id('appstorefront')}'))['count'];
    expect(shown().length, total);
    expect(app.read(deploymentHistoryProvider).requireValue.hasOlder(app: id('appstorefront')), isFalse);
  });

  testApp('a deployment that ends moves from running to recent by itself', (tester) async {
    final mock = await startMock(tester, speed: 20);
    await openApp(tester, mock, Routes.activity, size: tall);
    final r = await ask(tester, mock, '/deploy', method: 'POST', body: {'uuid': id('appreports')});
    final uuid = r['deployments'][0]['deployment_uuid'] as String;
    await tester.pump(const Duration(seconds: 11));
    await settle(tester, rounds: 3);
    expect(find.text('Running now'), findsOneWidget);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 900)));
    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(find.text('Running now'), findsNothing);
    final rows = tester.widgetList<DeploymentRow>(find.byType(DeploymentRow));
    expect(rows.first.deployment.uuid, uuid);
    expect(rows.first.deployment.status, 'finished');
  });

  testApp('deploying by tag from a button starts deployments', (tester) async {
    final mock = await startMock(tester, speed: 0.01);
    await openApp(tester, mock, Routes.activity);
    await tapAndSettle(tester, find.byTooltip('Deploy'));
    await choose(tester, 'Deploy by', 'Tag');
    expect(find.text('Pull request number'), findsNothing);
    await choose(tester, 'Tag', 'production');
    await tapAndSettle(tester, find.text('Deploy').last);
    expect(await ask(tester, mock, '/deployments'), isNotEmpty);
  });

  testApp('a failed deployment shows its log, hidden lines, search and details', (tester) async {
    final mock = await startMock(tester);
    await openApp(tester, mock, Routes.deployment(id('deployfailed')));
    Finder line(String text) => find.textContaining(text, findRichText: true);
    expect(line('Deployment failed. Removing'), findsOneWidget);
    expect(line('docker run -d'), findsNothing);
    await tapAndSettle(tester, find.byTooltip('Show debug lines'));
    await tester.enterText(find.byType(TextField), 'docker run');
    await settle(tester, rounds: 2);
    expect(line('docker run -d'), findsOneWidget);
    expect(line('Deployment failed. Removing'), findsNothing);
    await tapAndSettle(tester, find.text('Details').first);
    expect(find.text('Greet subscribers by their first name'), findsOneWidget);
    expect(find.text('Webhook'), findsOneWidget);
  });

  testApp('redeploy starts a new deployment and opens it', (tester) async {
    final mock = await startMock(tester, speed: 0.01);
    final app = await openApp(tester, mock, Routes.deployment(id('deployfinished')));
    await tapAndSettle(tester, find.text('Redeploy'));
    await tapAndSettle(tester, find.text('Rebuild without cache'));
    await tapAndSettle(tester, find.text('Redeploy').last);
    final running = await ask(tester, mock, '/deployments') as List;
    expect(running.single['force_rebuild'], true);
    expect(app.read(routerProvider).state.uri.path, Routes.deployment(running.single['deployment_uuid'] as String));
    expect(find.text('Cancel deployment'), findsOneWidget);
    await tapAndSettle(tester, find.text('Cancel deployment'));
    await tapAndSettle(tester, find.text('Cancel deployment').last);
    expect(await ask(tester, mock, '/deployments'), isEmpty);
    expect(find.text('Redeploy'), findsOneWidget);
  });

  testApp('without read:sensitive the log explains itself', (tester) async {
    final mock = await startMock(tester);
    await openApp(tester, mock, Routes.deployment(id('deployfailed')), token: MockCoolify.deployToken);
    expect(find.text('Logs are hidden'), findsOneWidget);
  });

  testApp('a token that may not deploy gets a plain reason', (tester) async {
    final mock = await startMock(tester);
    await openApp(tester, mock, Routes.deployment(id('deployfailed')), token: MockCoolify.readToken);
    await tapAndSettle(tester, find.text('Redeploy'));
    await tapAndSettle(tester, find.text('Redeploy').last);
    expect(find.textContaining('deploy'), findsWidgets);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(await ask(tester, mock, '/deployments'), isEmpty);
  });

  testApp('an unknown deployment says it is not there', (tester) async {
    final mock = await startMock(tester);
    await openApp(tester, mock, Routes.deployment('nothere'));
    expect(find.text('Not found'), findsOneWidget);
  });

  test('a log that is not JSON is still shown', () {
    expect(parseDeployLogs('plain text').single.output, 'plain text');
    expect(parseDeployLogs(null), isEmpty);
    expect(parseDeployLogs('[{"output":"b","order":2},{"output":"a","order":1}]').map((l) => l.output), ['a', 'b']);
  });

  test('the merged history never skips over deployments that were not loaded', () {
    Deployment d(String app, int day) =>
        Deployment(uuid: '$app$day', appName: app, appUuid: app, status: 'finished', createdAt: DateTime(2027, 1, day));
    final s = HistoryState(
      apps: const [],
      loaded: {
        'busy': AppHistory([d('busy', 20), d('busy', 19)], 50),
        'quiet': AppHistory([d('quiet', 21), d('quiet', 3)], 2),
      },
    );
    expect(s.finished().map((x) => x.uuid), ['quiet21', 'busy20', 'busy19']);
    expect(s.hasOlder(), isTrue);
  });
}
