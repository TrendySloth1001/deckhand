import 'package:deckhand/core/router.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';

import '../../../tool/mock/mock_coolify.dart';
import '../../support/app.dart';
import 'support.dart';

void main() {
  final sources = Routes.settings('sources');

  screenTest('lists sources and edits one', (tester) async {
    final mock = await startMock(tester);
    await openScreen(tester, mock, sources);
    expect(find.text('Public GitHub'), findsNothing);
    expect(find.text('Example Gitea'), findsOneWidget);
    await tapText(tester, 'example-deployer');
    expect(find.text('FAKE-github-client-secret'), findsNothing);
    await tapOn(tester, find.text('Edit').first);
    await type(tester, 'Name', 'renamed-app');
    await tapText(tester, 'Save');
    expect((await listOf(tester, mock, '/github-apps')).map((a) => a['name']), contains('renamed-app'));
    expect(find.text('renamed-app'), findsWidgets);
  });

  screenTest('a new web address keeps the API address', (tester) async {
    final mock = await startMock(tester);
    final before = (await listOf(tester, mock, '/github-apps')).firstWhere((a) => a['id'] == 2)['api_url'];
    await openScreen(tester, mock, '$sources/github/2');
    await tapOn(tester, find.text('Edit').first);
    await type(tester, 'HTML URL', 'https://git.example.org');
    await tapText(tester, 'Save');
    final now = (await listOf(tester, mock, '/github-apps')).firstWhere((a) => a['id'] == 2);
    expect((now['html_url'], now['api_url']), ('https://git.example.org', before));
  });

  screenTest('shows repositories and branches', (tester) async {
    final mock = await startMock(tester);
    await openScreen(tester, mock, '$sources/github/2');
    await tapText(tester, 'Repositories');
    await tapText(tester, 'acme-example/storefront');
    expect(find.text('feature/new-checkout'), findsOneWidget);
  });

  screenTest('a source in use stays, an unused one goes', (tester) async {
    final mock = await startMock(tester);
    final app = await openScreen(tester, mock, '$sources/github/2');
    Future<void> delete(String name) async {
      await tapText(tester, 'Delete source');
      await tester.enterText(find.byType(TextField), name);
      await tester.pump();
      await tapText(tester, 'Delete');
    }

    await delete('example-deployer');
    expect(find.textContaining('is being used by'), findsOneWidget);
    // The message covers the button until it goes away.
    await tester.pump(const Duration(seconds: 7));
    app.read(routerProvider).go('$sources/gitlab/1');
    await settle(tester);
    await delete('Example GitLab');
    expect(await listOf(tester, mock, '/gitlab-apps'), isEmpty);
  });

  screenTest('adds a GitLab and a GitHub app', (tester) async {
    final mock = await startMock(tester);
    await openScreen(tester, mock, sources);
    await tapOn(tester, find.byTooltip('New source'));
    await tapText(tester, 'GitLab App');
    await type(tester, 'Name', 'second-gitlab');
    await tapText(tester, 'Add source');
    expect(find.text('second-gitlab'), findsOneWidget);
    await tapOn(tester, find.byTooltip('New source'));
    await tapText(tester, 'GitHub App');
    await tapText(tester, 'Add source');
    expect(find.text('App ID is needed.'), findsOneWidget);
    const values = {
      'Name': 'second-github',
      'App ID': '12',
      'Installation ID': '34',
      'Client ID': 'FAKE-id',
      'Client secret': 'FAKE-secret',
      'Webhook secret': 'FAKE-hook',
    };
    for (final MapEntry(:key, :value) in values.entries) {
      await type(tester, key, value);
    }
    await tapText(tester, 'Choose');
    await tapText(tester, (await listOf(tester, mock, '/security/keys')).first['name'] as String);
    await tapText(tester, 'Add source');
    final made = (await listOf(tester, mock, '/github-apps')).firstWhere((a) => a['name'] == 'second-github');
    expect((made['app_id'], made['custom_port']), (12, 22));
  });

  screenTest('Gitea can only be read, and hidden secrets say so', (tester) async {
    final mock = await startMock(tester);
    final app = await openScreen(tester, mock, '$sources/gitea/1', token: MockCoolify.readToken);
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Delete source'), findsNothing);
    expect(find.textContaining('may not read secrets'), findsWidgets);
    app.read(routerProvider).go('$sources/gitlab/99');
    await settle(tester);
    expect(find.text('This source is not here'), findsOneWidget);
  });
}
