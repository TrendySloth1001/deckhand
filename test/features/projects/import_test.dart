import 'package:deckhand/core/router.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/mock/mock_coolify.dart';
import '../../support/app.dart';
import 'support.dart';

/// Creating takes several requests after each other, which is slow on a busy computer. So this waits for the result.
Future<void> create(WidgetTester tester, Finder result) async {
  await tapText(tester, 'Create');
  for (var i = 0; i < 40 && result.evaluate().isEmpty; i++) {
    await settle(tester, rounds: 4);
  }
  expect(result, findsWidgets);
}

void main() {
  Future<MockCoolify> open(WidgetTester tester, {String token = MockCoolify.rootToken}) async {
    final mock = await startMock(tester);
    await openScreen(tester, mock, Routes.import, token: token);
    return mock;
  }

  screenTest('a repository in a new project, with a domain, deploys at once', (tester) async {
    final mock = await open(tester);
    await tapText(tester, 'acme-example/newsletter');
    await tapText(tester, 'develop');
    await tapText(tester, 'New project');
    await type(tester, 'Domain', 'not a domain');
    await tapText(tester, 'Create');
    expect(find.textContaining('Enter a domain'), findsOneWidget);
    expect((await listOf(tester, mock, '/projects')).where((p) => p['name'] == 'newsletter'), isEmpty);
    await type(tester, 'Domain', 'news.example.org');
    await type(tester, 'Name', 'news-app');
    await create(tester, find.text('1 in total'));
    final projects = (await listOf(tester, mock, '/projects')).where((p) => p['name'] == 'newsletter');
    expect(projects, hasLength(1));
    final app = (await listOf(tester, mock, '/applications')).firstWhere((a) => a['name'] == 'news-app');
    expect(
      (app['git_repository'], app['git_branch'], app['fqdn']),
      ('acme-example/newsletter', 'develop', 'https://news.example.org'),
    );
    expect(find.text('1 in total'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('Deploy from GitHub'), findsNothing);
    expect(find.text('news-app'), findsWidgets);
  });

  screenTest('a public address in a project that exists', (tester) async {
    final mock = await open(tester);
    await tapText(tester, 'Use a public address instead');
    await tapText(tester, 'Online shop');
    await tapText(tester, 'staging');
    await type(tester, 'Repository URL', 'https://github.com/acme-example/site');
    await type(tester, 'Name', 'public-site');
    await create(tester, find.text('1 in total'));
    final app = (await listOf(tester, mock, '/applications')).firstWhere((a) => a['name'] == 'public-site');
    expect(app['git_repository'], contains('acme-example/site'));
  });

  screenTest('trying again after an error does not make a second project', (tester) async {
    final mock = await open(tester);
    await tapText(tester, 'acme-example/storefront');
    await tapText(tester, 'main');
    await tapText(tester, 'New project');
    await type(tester, 'Name', 'second-shop');
    // Another application has this domain, which Coolify only says after the project was made.
    await type(tester, 'Domain', 'https://shop.example.com');
    await create(tester, find.textContaining('onflict'));
    expect((await listOf(tester, mock, '/projects')).where((p) => p['name'] == 'storefront'), hasLength(1));
    await type(tester, 'Domain', 'https://free.example.com');
    await create(tester, find.text('1 in total'));
    expect((await listOf(tester, mock, '/projects')).where((p) => p['name'] == 'storefront'), hasLength(1));
    expect((await listOf(tester, mock, '/applications')).map((a) => a['name']), contains('second-shop'));
  });

  screenTest('a choice can be changed, and a token that only reads gets an explanation', (tester) async {
    await open(tester, token: MockCoolify.readToken);
    await tapText(tester, 'acme-example/newsletter');
    await tapText(tester, 'acme-example/newsletter');
    expect(find.text('Choose a repository'), findsOneWidget);
    await tapText(tester, 'acme-example/newsletter');
    await tapText(tester, 'main');
    await tapText(tester, 'New project');
    await create(tester, find.textContaining('Missing required permissions'));
  });
}
