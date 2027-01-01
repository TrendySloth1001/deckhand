import 'package:deckhand/core/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/mock/mock_coolify.dart';
import '../../support/app.dart';
import 'support.dart';

void main() {
  screenTest('lists projects with counts, searches and sorts', (tester) async {
    final mock = await startMock(tester);
    await openScreen(tester, mock, Routes.projects);
    expect(find.text('Online shop'), findsOneWidget);
    expect(find.text('2 environments · 8 resources'), findsOneWidget);
    await tapText(tester, 'Name A–Z');
    await tapText(tester, 'Most resources');
    expect(
      tester.getTopLeft(find.text('Online shop')).dy,
      lessThan(tester.getTopLeft(find.text('Empty project')).dy + 1),
    );
    await tester.enterText(find.byType(TextField), 'report');
    await settle(tester);
    expect(find.text('Reports'), findsOneWidget);
    expect(find.text('Online shop'), findsNothing);
    await tester.enterText(find.byType(TextField), 'zzz');
    await settle(tester);
    expect(find.text('No matching projects'), findsOneWidget);
  });

  screenTest('creates a project, and shows a refused name under its field', (tester) async {
    final mock = await startMock(tester);
    await openScreen(tester, mock, Routes.projects);
    await tapOn(tester, find.byTooltip('New project'));
    await type(tester, 'Name', 'ab');
    await tapText(tester, 'Create project');
    expect(find.text('Use at least 3 characters.'), findsOneWidget);
    await type(tester, 'Name', 'Bad; name');
    await tapText(tester, 'Create project');
    expect(find.textContaining('may only contain letters'), findsWidgets);
    await type(tester, 'Name', 'Garden');
    await tapText(tester, 'Create project');
    expect((await listOf(tester, mock, '/projects')).map((p) => p['name']), contains('Garden'));
    expect(find.text('production'), findsOneWidget);
  });

  screenTest('edits a project and deletes an empty one', (tester) async {
    final mock = await startMock(tester);
    await openScreen(tester, mock, Routes.project(empty));
    await tapText(tester, 'Settings');
    await tapText(tester, 'Edit');
    await type(tester, 'Name', 'Renamed');
    await type(tester, 'Description', '');
    await tapText(tester, 'Save');
    final saved = await ask(tester, mock, (api) => api.getObject('/projects/$empty'));
    expect((saved['name'], saved['description']), ('Renamed', null));
    expect(find.text('No description'), findsOneWidget);
    await tapText(tester, 'Delete project');
    await tester.enterText(find.byType(TextField), 'Renamed');
    await tester.pump();
    await tapText(tester, 'Delete');
    expect((await listOf(tester, mock, '/projects')).map((p) => p['uuid']), isNot(contains(empty)));
    expect(find.text('Online shop'), findsOneWidget);
  });

  screenTest('a project with resources cannot be deleted', (tester) async {
    final mock = await startMock(tester);
    await openScreen(tester, mock, Routes.project(shop));
    await tapText(tester, 'Settings');
    expect(find.textContaining('still has resources'), findsOneWidget);
    await tapText(tester, 'Delete project');
    expect(find.text('Delete this project?'), findsNothing);
  });

  screenTest('creates, renames and deletes an environment', (tester) async {
    final mock = await startMock(tester);
    await openScreen(tester, mock, Routes.project(empty));
    await tapOn(tester, find.byTooltip('New environment'));
    await type(tester, 'Name', 'production');
    await tapText(tester, 'Create environment');
    expect(find.textContaining('already exists'), findsOneWidget);
    await type(tester, 'Name', 'testing');
    await tapText(tester, 'Create environment');
    expect(find.text('No resources yet'), findsOneWidget);
    await tapText(tester, 'Settings');
    await tapText(tester, 'Edit');
    await type(tester, 'Name', 'trials');
    await type(tester, 'Description', 'For trying things');
    await tapText(tester, 'Save');
    final names = (await listOf(tester, mock, '/projects/$empty/environments')).map((e) => e['name']);
    expect(names, contains('trials'));
    expect(find.text('For trying things'), findsOneWidget);
    await tapText(tester, 'Delete environment');
    await tester.enterText(find.byType(TextField), 'trials');
    await tester.pump();
    await tapText(tester, 'Delete');
    expect(await listOf(tester, mock, '/projects/$empty/environments'), hasLength(1));
    expect(find.text('production'), findsOneWidget);
  });

  screenTest('an environment opened by name survives a new name', (tester) async {
    final mock = await startMock(tester);
    await openScreen(tester, mock, Routes.environment(empty, 'production'));
    await tapText(tester, 'Settings');
    await tapText(tester, 'Edit');
    await type(tester, 'Name', 'live / main');
    await tapText(tester, 'Save');
    expect(find.text('live / main'), findsWidgets);
    expect(find.text('Not found'), findsNothing);
  });

  screenTest('groups, searches and filters resources', (tester) async {
    final mock = await startMock(tester);
    await openScreen(tester, mock, Routes.environment(shop, shopProduction));
    for (final text in ['storefront', 'shop-postgres', 'job-queue', 'Applications', 'Databases', 'Services']) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    await tapText(tester, 'Any status');
    await tapText(tester, 'Unhealthy');
    expect(find.text('checkout-api'), findsOneWidget);
    expect(find.text('storefront'), findsNothing);
    await tapOn(tester, find.text('Unhealthy').first);
    await tapText(tester, 'Any status');
    await tester.enterText(find.byType(TextField), 'postgres');
    await settle(tester);
    expect(find.text('shop-postgres'), findsOneWidget);
    expect(find.text('storefront'), findsNothing);
  });

  screenTest('finds databases the environment leaves out', (tester) async {
    final mock = await startMock(tester);
    await openScreen(tester, mock, Routes.environment(uid('projectreports'), reportsProduction));
    expect(find.text('reports-clickhouse'), findsOneWidget);
    expect(find.text('ClickHouse'), findsOneWidget);
  });

  screenTest('stops, starts and deploys from the list', (tester) async {
    final mock = await startMock(tester);
    await openScreen(tester, mock, Routes.environment(shop, shopProduction));
    await tapOn(tester, find.byTooltip('Actions for shop-postgres'));
    await tapText(tester, 'Stop');
    expect(find.text('Stop shop-postgres?'), findsOneWidget);
    await tapText(tester, 'Stop');
    await settle(tester, rounds: 30);
    final stopped = await ask(tester, mock, (api) => api.getObject('/databases/${uid('dbshoppostgres')}'));
    expect('${stopped['status']}', startsWith('exited'));
    await tester.drag(find.byType(ListView), const Offset(0, 1200));
    await tester.fling(find.byType(ListView), const Offset(0, 400), 1200);
    await settle(tester, rounds: 30);
    await tapOn(tester, find.byTooltip('Actions for shop-postgres'));
    await tapText(tester, 'Start');
    await settle(tester, rounds: 30);
    final started = await ask(tester, mock, (api) => api.getObject('/databases/${uid('dbshoppostgres')}'));
    expect('${started['status']}', isNot(startsWith('exited')));
    Future<int> deployments() async =>
        (await ask(tester, mock, (api) => api.getObject('/deployments/applications/${uid('appstorefront')}')))['count']
            as int;
    final before = await deployments();
    await tapOn(tester, find.byTooltip('Actions for storefront'));
    await tapText(tester, 'Redeploy');
    expect(await deployments(), before + 1);
  });

  screenTest('says why when something is missing or not allowed', (tester) async {
    final mock = await startMock(tester);
    final app = await openScreen(tester, mock, Routes.project('nothing'), token: MockCoolify.readToken);
    expect(find.text('Project not found.'), findsOneWidget);
    app.read(routerProvider).go(Routes.environment(shop, shopProduction));
    await settle(tester);
    await tapOn(tester, find.byTooltip('Actions for shop-postgres'));
    await tapText(tester, 'Restart');
    await tapText(tester, 'Restart');
    expect(find.textContaining('ermission'), findsOneWidget);
  });
}
