import 'package:deckhand/core/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/mock/mock_coolify.dart';
import 'support.dart';

void main() {
  Future<MockCoolify> open(WidgetTester tester, {String token = MockCoolify.rootToken}) async {
    final mock = await startMock(tester);
    await openScreen(tester, mock, Routes.newResource(empty, emptyProduction), token: token);
    return mock;
  }

  screenTest('public repository', (tester) async {
    final mock = await open(tester);
    await tapText(tester, 'Public Git repository');
    await type(tester, 'Repository URL', 'not an address');
    await tapText(tester, 'Create');
    expect(find.textContaining('starts with https://'), findsOneWidget);
    await type(tester, 'Repository URL', 'https://git.example.com/acme/site');
    await type(tester, 'Name', 'new-site');
    await tapText(tester, 'Create');
    final app = (await listOf(tester, mock, '/applications')).firstWhere((a) => a['name'] == 'new-site');
    expect((app['build_pack'], app['ports_exposes'], app['git_branch']), ('railpack', '3000', 'main'));
    expect(find.text('New resource'), findsNothing);
  });

  screenTest('only asks what the build pack needs', (tester) async {
    final mock = await open(tester);
    await tapText(tester, 'Public Git repository');
    expect(find.text('Port *'), findsOneWidget);
    await tapText(tester, 'Railpack');
    await tapText(tester, 'Docker Compose');
    expect(find.text('Port *'), findsNothing);
    expect(find.text('Compose file *'), findsOneWidget);
    await type(tester, 'Repository URL', 'https://git.example.com/acme/stack');
    await type(tester, 'Name', 'new-stack');
    await tapText(tester, 'Create');
    final app = (await listOf(tester, mock, '/applications')).firstWhere((a) => a['name'] == 'new-stack');
    expect(app['build_pack'], 'dockercompose');
  });

  screenTest('GitHub app: source, repository, branch', (tester) async {
    final mock = await open(tester);
    await tapText(tester, 'Git repository with a GitHub App');
    expect(find.text('Public GitHub'), findsNothing);
    await tapText(tester, 'example-deployer');
    await tapText(tester, 'acme-example/newsletter');
    await tapText(tester, 'develop');
    await type(tester, 'Name', 'from-github');
    await tapText(tester, 'Create');
    final app = (await listOf(tester, mock, '/applications')).firstWhere((a) => a['name'] == 'from-github');
    expect((app['git_repository'], app['git_branch'], app['source_id']), ('acme-example/newsletter', 'develop', 2));
  });

  screenTest('closing the form keeps the choices, and they can be changed', (tester) async {
    await open(tester);
    await tapText(tester, 'Git repository with a Gitea or Forgejo App');
    await tapText(tester, 'Example Gitea');
    await tapText(tester, 'Cancel');
    expect(find.text('Enter details'), findsOneWidget);
    await tapText(tester, 'Git repository with a Gitea or Forgejo App');
    expect(find.text('Databases'), findsOneWidget);
  });

  screenTest('Gitea app and deploy key', (tester) async {
    final mock = await open(tester);
    await tapText(tester, 'Git repository with a Gitea or Forgejo App');
    await tapText(tester, 'Example Gitea');
    await type(tester, 'Repository', 'acme/tool');
    await type(tester, 'Name', 'from-gitea');
    await tapText(tester, 'Create');
    final container = await openScreen(tester, mock, Routes.newResource(empty, emptyProduction));
    expect(container.read(routerProvider).state.uri.path, endsWith('/new'));
    await tapText(tester, 'Private Git repository with a deploy key');
    await type(tester, 'Repository URL', 'git@git.example.com:acme/private.git');
    await tapText(tester, 'Choose');
    final key = (await listOf(tester, mock, '/security/keys')).first['name'] as String;
    await tapText(tester, key);
    await type(tester, 'Name', 'from-key');
    await tapText(tester, 'Create');
    final names = (await listOf(tester, mock, '/applications')).map((a) => a['name']);
    expect(names, containsAll(['from-gitea', 'from-key']));
  });

  screenTest('Dockerfile, image and Compose', (tester) async {
    final mock = await open(tester);
    Future<void> again() => openScreen(tester, mock, Routes.newResource(empty, emptyProduction));
    await tapText(tester, 'Dockerfile');
    await type(tester, 'Dockerfile', 'FROM nginx\nEXPOSE 80');
    await type(tester, 'Name', 'from-dockerfile');
    await tapText(tester, 'Create');
    await again();
    await tapText(tester, 'Docker image');
    await type(tester, 'Image name', 'nginx');
    await type(tester, 'Name', 'from-image');
    await tapText(tester, 'Create');
    await again();
    await tapText(tester, 'Docker Compose');
    await type(tester, 'Docker Compose file', 'nothing: here');
    await type(tester, 'Name', 'from-compose');
    await tapText(tester, 'Create');
    expect(find.textContaining('must contain a "services" section'), findsWidgets);
    await type(tester, 'Docker Compose file', 'services:\n  app:\n    image: nginx\n');
    await tapText(tester, 'Create');
    final apps = await listOf(tester, mock, '/applications');
    expect(apps.firstWhere((a) => a['name'] == 'from-dockerfile')['dockerfile'], 'FROM nginx\nEXPOSE 80');
    expect(apps.firstWhere((a) => a['name'] == 'from-image')['docker_registry_image_name'], 'nginx');
    expect((await listOf(tester, mock, '/services')).map((s) => s['name']), contains('from-compose'));
  });

  screenTest('every database type', (tester) async {
    final mock = await open(tester);
    const types = {
      'PostgreSQL': 'postgresql',
      'MySQL': 'mysql',
      'MariaDB': 'mariadb',
      'Redis / Valkey': 'redis',
      'KeyDB': 'keydb',
      'Dragonfly': 'dragonfly',
      'MongoDB': 'mongodb',
      'ClickHouse': 'clickhouse',
      'SQLite': 'sqlite',
    };
    for (final MapEntry(key: label, value: engine) in types.entries) {
      await openScreen(tester, mock, Routes.newResource(empty, emptyProduction));
      await tapText(tester, label);
      await type(tester, 'Name', 'new-$engine');
      await tapText(tester, 'Create');
    }
    final made = {for (final d in await listOf(tester, mock, '/databases')) d['name']: d};
    for (final engine in types.values) {
      expect(made['new-$engine']?['database_type'], 'standalone-$engine');
    }
    expect(made['new-postgresql']!['image'], 'postgres:18-alpine');
  });

  screenTest('one-click service from the list Coolify gives', (tester) async {
    final mock = await open(tester);
    final before = (await listOf(tester, mock, '/services')).length;
    await tapText(tester, 'One-click service');
    expect(find.text('6 available'), findsOneWidget);
    expect(await listOf(tester, mock, '/services'), hasLength(before));
    await tapText(tester, 'Uptime Kuma');
    await type(tester, 'Name', 'watcher');
    await tapText(tester, 'Create');
    final made = (await listOf(tester, mock, '/services')).firstWhere((s) => s['name'] == 'watcher');
    expect(made['service_type'], 'uptime-kuma');
  });

  screenTest('asks for a destination when there are two', (tester) async {
    final mock = await startMock(tester);
    final second = await ask(
      tester,
      mock,
      (api) =>
          api.post('/servers/${uid('servermain')}/destinations', body: {'name': 'second-network', 'network': 'second'}),
    );
    await openScreen(tester, mock, Routes.newResource(empty, emptyProduction));
    await tapText(tester, 'MySQL');
    expect(find.text('Choose a server'), findsOneWidget);
    await tapText(tester, 'second-network');
    await type(tester, 'Name', 'placed');
    await tapText(tester, 'Create');
    final made = (await listOf(tester, mock, '/databases')).firstWhere((d) => d['name'] == 'placed');
    expect((made['destination'] as Map)['uuid'], (second as Map)['uuid']);
  });

  screenTest('a token that may only read gets an explanation', (tester) async {
    await open(tester, token: MockCoolify.readToken);
    await tapText(tester, 'One-click service');
    expect(find.text('Not allowed'), findsOneWidget);
    expect(find.byType(EditableText), findsNothing);
  });
}
