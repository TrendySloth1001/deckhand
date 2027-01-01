import 'support.dart';

void main() {
  appTest('shared variables in every scope', (t) async {
    await t.open('/more/shared-variables');
    await t.tapText('SUPPORT_EMAIL');
    await t.press('Edit');
    await t.type('Name', 'HELP_EMAIL');
    await t.press('Save');
    expect((await t.ask((api) => api.getList('/team/envs'))).map((e) => e['key']), contains('HELP_EMAIL'));

    for (final (tab, path) in [
      ('Project', '/projects/${id('projectshop')}/envs'),
      ('Environment', '/projects/${id('projectshop')}/environments/${id('envshopproduction')}/envs'),
      ('Server', '/servers/${id('servermain')}/envs'),
    ]) {
      await t.tap(find.descendant(of: find.byType(AppTabs), matching: find.text(tab)));
      await t.press('Add');
      await t.type('Name', 'FROM_TEST');
      await t.type('Value', '1');
      await t.press('Add');
      expect((await t.ask((api) => api.getList(path))).map((e) => e['key']), contains('FROM_TEST'), reason: tab);
    }
    await t.tapText('FROM_TEST');
    await t.press('Delete');
    await t.agree('FROM_TEST');
    final left = await t.ask((api) => api.getList('/servers/${id('servermain')}/envs'));
    expect(left.map((e) => e['key']), isNot(contains('FROM_TEST')));
  });

  appTest('creates, renames, deploys and deletes a tag', (t) async {
    Future<List<Object?>> names() async => [for (final x in await t.ask((api) => api.getList('/tags'))) x['name']];
    await t.open('/more/tags');
    final used = (await t.ask((api) => api.getList('/applications/$shop/tags'))).first['name'] as String;
    await t.icon('New tag');
    await t.type('Name', used);
    await t.press('Create');
    expect(find.textContaining('already exists'), findsOneWidget);
    await t.type('Name', 'fresh');
    await t.press('Create');
    await t.tapText('fresh');
    await t.tapText('Rename');
    await t.type('Name', 'older');
    await t.press('Save');
    expect(await names(), contains('older'));
    await t.tapText('older');
    await t.tapText('Delete');
    await t.agree('older');
    expect(await names(), isNot(contains('older')));
    await t.tapText(used);
    await t.tapText('Deploy');
    await t.press('Deploy');
    expect(find.textContaining('started'), findsOneWidget);
  });

  appTest('adds, edits, syncs and deletes integration tokens', (t) async {
    const path = '/security/integration-tokens';
    await t.open('/more/integration-tokens');
    await t.icon('Add token');
    await t.tapText('HashiCorp Vault');
    await t.type('Name', 'Team vault');
    await t.type('Base URL', 'https://vault.example.com');
    await t.type('Token', 'FAKE-token');
    await t.press('Add');
    final all = await t.ask((api) => api.getList(path));
    expect(all.last['name'], 'Team vault');
    await t.tapText('Team vault');
    await t.press('Edit');
    await t.type('Name', 'Old vault');
    await t.press('Save');
    expect(find.text('Old vault'), findsWidgets);
    await t.reveal(find.text('Delete token').last);
    await t.press('Delete token');
    await t.agree('Old vault');
    expect((await t.ask((api) => api.getList(path))).length, 2);

    await t.tapText('Example DNS');
    expect(find.text('internal.example.com'), findsOneWidget);
    await t.press('Sync');
    expect(find.text('Found 2 zones'), findsOneWidget);
    await t.press('Edit');
    await t.toggle('Cloudflare Tunnel');
    await t.press('Save');
    expect((await t.ask((api) => api.getObject('$path/${id('integrationdns')}')))['capabilities'], ['dns', 'tunnel']);
    await t.reveal(find.text('Delete token').last);
    await t.press('Delete token');
    await t.agree('Example DNS');
    expect(find.textContaining('in use by'), findsOneWidget);
  });

  appTest('releases and makes the DNS record of a service', (t) async {
    Future<List<Map<String, dynamic>>> records() async => (await t.ask(
      (api) => api.getObject('/services/$wiki/dns'),
    )).objects('hostnames').expand((h) => h.objects('records')).toList();
    await t.open('/more/dns');
    expect(find.text('internal.example.com'), findsOneWidget);
    await t.reveal(find.text('team-wiki'));
    await t.tapText('team-wiki');
    await t.press('Stop managing');
    await t.press('Stop managing');
    expect(await records(), isEmpty);
    await t.press('Create record');
    await t.press('Create');
    expect((await records()).single['owned'], isTrue);
  });
}
