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

  appTest('a DNS record can be let go and made again', appPath('appstorefront', tab: 'dns'), (tester, t) async {
    Future<int> records() async => [
      for (final h in (await t.ask((api) => api.getObject('/applications/${uid('appstorefront')}/dns')))['hostnames'])
        ...h['records'] as List,
    ].length;
    expect(await records(), 1);
    await t.tapButton('Let go');
    await t.tapButton('Let go');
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

  appTest('findings can be filtered and opened', appPath('appcheckout', tab: 'security'), (tester, t) async {
    expect(find.text('Update now'), findsOneWidget);
    await t.show(find.text('Any severity'));
    await t.tapText('Any severity');
    await t.tapText('Critical');
    await t.show(find.text('EXAMPLE-2026-1001'));
    expect(find.text('EXAMPLE-2026-1002'), findsNothing);
    await t.tapText('EXAMPLE-2026-1001');
    expect(find.text('Attackers are using this, according to CISA.'), findsOneWidget);
  });

  appTest('scanning that is off for the server is explained', appPath('appguides', tab: 'security'), (tester, t) async {
    expect(find.textContaining('Image scanning is off for'), findsOneWidget);
    expect(find.text('Open server'), findsOneWidget);
  });
}
