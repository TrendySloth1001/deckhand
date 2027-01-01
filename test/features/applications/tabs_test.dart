import 'package:deckhand/ui/ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  Future<List<dynamic>> previews(AppTester t, String app) async =>
      await t.ask((api) => api.get('/applications/${uid(app)}/previews')) as List<dynamic>;

  appTest('a preview can be made, changed and deleted', appPath('appstorefront', tab: 'previews'), (tester, t) async {
    expect(find.text('Preview #41'), findsOneWidget);
    await t.tapButton('New');
    await t.type('Pull request number', '52');
    await t.tapButton('Create');
    expect(await previews(t, 'appstorefront'), hasLength(3));
    expect(find.text('Preview #52'), findsWidgets);

    await t.edit('Domains');
    await t.type('Domains', 'https://fifty-two.example.com');
    await t.tapButton('Save');
    expect((await previews(t, 'appstorefront')).last['domains'], 'https://fifty-two.example.com');

    await t.tap(find.byTooltip('More actions'));
    await t.tapText('Delete');
    await tester.enterText(find.byType(AppTextField).last, 'Preview 52');
    await tester.pump();
    await t.tapButton('Delete');
    expect(await previews(t, 'appstorefront'), hasLength(2));
    expect(find.text('Preview #52'), findsNothing);
  });

  appTest('a preview of an image needs a tag', appPath('appresizer', tab: 'previews'), (tester, t) async {
    await t.tapButton('New');
    await t.type('Preview number', '7');
    await t.tapButton('Create');
    expect(find.text('Docker tag is needed.'), findsOneWidget);
    await t.type('Docker tag', 'pr_7');
    await t.tapButton('Create');
    expect((await previews(t, 'appresizer')).single['docker_registry_image_tag'], 'pr_7');
  });

  appTest('a server can be added and removed', appPath('appstorefront', tab: 'servers'), (tester, t) async {
    Future<int> servers() async =>
        (await t.ask((api) => api.getList('/applications/${uid('appstorefront')}/destinations'))).length;
    await t.tapButton('Add');
    await t.tap(find.textContaining('Network ').last);
    expect(await servers(), 2);
    final remove = find.byIcon(LucideIcons.trash2);
    await t.tap(remove);
    final name = tester.widget<AppTextField>(find.byType(AppTextField).last).hint!;
    await tester.enterText(find.byType(AppTextField).last, name);
    await tester.pump();
    await t.tapButton('Remove');
    expect(await servers(), 1);
  });

  appTest('a DNS record can be given up and made again', appPath('appstorefront', tab: 'dns'), (tester, t) async {
    Future<int> records() async => [
      for (final h in (await t.ask((api) => api.getObject('/applications/${uid('appstorefront')}/dns')))['hostnames'])
        ...h['records'] as List,
    ].length;
    expect(await records(), 1);
    await t.tapButton('Stop managing');
    await t.tapButton('Stop managing');
    expect(await records(), 0);
    await t.tap(find.widgetWithText(AppButton, 'Create record').first);
    await t.tapButton('Create');
    expect(await records(), 1);
  });

  appTest('a DNS record that points elsewhere is only replaced after asking', appPath('appcheckout', tab: 'dns'), (
    tester,
    t,
  ) async {
    await t.tapButton('Create record');
    await t.tapButton('Create');
    expect(find.textContaining('198.51.100.99'), findsOneWidget);
    await t.tapButton('Replace');
    final dns = await t.ask((api) => api.getObject('/applications/${uid('appcheckout')}/dns'));
    expect(dns['hostnames'][0]['records'], hasLength(1));
  });

  appTest('the scan leads to the one list of vulnerabilities', appPath('appcheckout', tab: 'security'), (
    tester,
    t,
  ) async {
    expect(find.text('Update now'), findsOneWidget);
    await t.tapText('Vulnerabilities');
    await t.show(find.text('EXAMPLE-2026-1001'));
  });

  appTest(
    'deleting a live record, replacing one and removing a server ask who you are',
    appPath('appstorefront', tab: 'dns'),
    (tester, t) async {
      Future<int> records(String app) async => [
        for (final h in (await t.ask((api) => api.getObject('/applications/${uid(app)}/dns')))['hostnames'])
          ...h['records'] as List,
      ].length;
      final stranger = Stranger();
      t.answeredBy(stranger);
      await t.tapButton('Stop managing');
      await t.tapText('Also delete the record');
      await t.tapButton('Stop managing');
      expect(stranger.asked, ['Delete the DNS record']);
      expect(await records('appstorefront'), 1);

      await openAgain(t, appPath('appcheckout', tab: 'dns'));
      await t.tapButton('Create record');
      await t.tapButton('Create');
      await t.tapButton('Replace');
      expect(stranger.asked.last, 'Replace the DNS record');
      expect(await records('appcheckout'), 0);
      expect(find.text('The record was left as it is.'), findsOneWidget);
      await t.tapButton('Cancel');

      Future<List<dynamic>> servers() =>
          t.ask((api) => api.getList('/applications/${uid('appstorefront')}/destinations'));
      await openAgain(t, appPath('appstorefront', tab: 'servers'));
      await t.tapButton('Add');
      await t.tap(find.textContaining('Network ').last);
      await t.tap(find.byIcon(LucideIcons.trash2));
      final name = tester.widget<AppTextField>(find.byType(AppTextField).last).hint!;
      await tester.enterText(find.byType(AppTextField).last, name);
      await tester.pump();
      await t.tapButton('Remove');
      expect(stranger.asked.last, 'Remove $name');
      expect(await servers(), hasLength(2));
    },
  );

  appTest('editing the domains of a preview keeps their ports', '/applications/${uid('appstorefront')}/previews/41', (
    tester,
    t,
  ) async {
    expect(find.text('https://41.shop.example.com:3001'), findsOneWidget);
    await t.edit('Domains');
    await t.type('Domains', 'https://41.shop.example.com:3001\nhttps://other.example.com');
    await t.tapButton('Save');
    final now = (await previews(t, 'appstorefront')).first;
    expect(now['domains'], 'https://41.shop.example.com,https://other.example.com');
    expect(now['domain_port_overrides'], {'https://41.shop.example.com': 3001});
  });

  appTest(
    'a Compose preview with a database service can be saved, and the other services keep their domains and ports',
    '/applications/${uid('appreports')}/previews/7',
    (tester, t) async {
      expect(find.text('cache'), findsNothing);
      await t.tapText('web');
      await t.type('Domains', 'https://seven.example.com:3000');
      await t.tapButton('Save');
      final now = (await previews(t, 'appreports')).single;
      expect(now['domains'], 'https://seven.example.com,https://mail.7.reports.example.com');
      expect(now['domain_port_overrides'], {
        'https://seven.example.com': 3000,
        'https://mail.7.reports.example.com': 8025,
      });
    },
  );

  appTest('scanning that is off for the server is explained', appPath('appguides', tab: 'security'), (tester, t) async {
    expect(find.textContaining('Image scanning is off for'), findsOneWidget);
    expect(find.text('Open server'), findsOneWidget);
  });
}
