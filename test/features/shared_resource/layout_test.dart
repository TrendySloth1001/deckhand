import 'support.dart';

void main() {
  final pages = [
    Routes.application(shop, tab: 'environment'),
    Routes.application(shop, tab: 'storage'),
    Routes.application(shop, tab: 'tasks'),
    Routes.application(shop, tab: 'logs'),
    Routes.application(shop, tab: 'manage'),
    Routes.application(id('applong'), tab: 'manage'),
    Routes.service(wiki, tab: 'environment'),
    Routes.service(wiki, tab: 'storage'),
    Routes.service(wiki, tab: 'containers'),
    Routes.service(wiki, tab: 'manage'),
    Routes.database(postgres, tab: 'environment'),
    '/applications/$shop/storages/${id('volumestorefront')}',
    '/applications/$shop/storages/${id('filestorefront')}',
    '/applications/$shop/tasks/${id('taskcache')}',
    '/more/shared-variables?tab=environment',
    '/more/tags',
    '/more/integration-tokens',
    '/more/integration-tokens/${id('integrationdns')}',
    '/more/secret-managers',
    '/more/secret-managers/applications/$shop',
    '/more/dns',
    '/more/dns/services/$wiki',
  ];

  /// Any overflow fails the test by itself. Scrolling makes the lower parts draw too.
  Future<void> walk(T t) async {
    for (final page in pages) {
      await t.go(page);
      expect(find.byType(ErrorState), findsNothing, reason: page);
      if (find.byType(ListView).evaluate().isEmpty) continue;
      for (var i = 0; i < 3; i++) {
        await t.tester.drag(find.byType(ListView).last, const Offset(0, -700), warnIfMissed: false);
        await t.tester.pump(const Duration(milliseconds: 100));
      }
    }
  }

  appTest('fits a small phone with large text', (t) async {
    await t.open(Routes.home, size: const Size(320, 640), textScale: 2);
    await walk(t);
    await t.go(Routes.application(shop, tab: 'environment'));
    await t.tapText('NODE_ENV');
    await t.press('Edit as text');
    await t.press('Cancel');
  });
  appTest('draws in the dark', (t) async {
    await t.open(Routes.home, brightness: Brightness.dark);
    await walk(t);
  });
  appTest('draws on a tablet', (t) async {
    await t.open(Routes.home, size: const Size(1200, 900));
    await walk(t);
  });
}
