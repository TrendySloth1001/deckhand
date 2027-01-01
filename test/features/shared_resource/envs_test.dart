import 'support.dart';

Future<Map<String, Map<String, dynamic>>> envs(T t, String path, {bool preview = false}) async => {
  for (final e in await t.ask((api) => api.getList('$path/envs')))
    if ((e['is_preview'] == true) == preview) '${e['key']}': e,
};

void main() {
  appTest('lists, adds, edits, locks and deletes a variable', (t) async {
    final path = '/applications/$shop';
    await t.open(Routes.application(shop, tab: 'environment'));
    expect(find.text('NODE_ENV'), findsOneWidget);
    expect(find.textContaining('Uses team variable SUPPORT_EMAIL'), findsOneWidget);
    final value = find.descendant(of: find.widgetWithText(DetailRow, 'Value'), matching: find.text('production'));
    expect(value, findsNothing);

    await t.tapText('NODE_ENV');
    expect(find.text('••••••••'), findsOneWidget);
    expect(value, findsNothing, reason: 'values stay hidden until asked for');
    await t.icon('Show Value');
    expect(value, findsOneWidget);

    await t.pressIn('Environment variables', 'Edit');
    await t.type('Value', 'staging');
    await t.press('Save');
    final changed = (await envs(t, path))['NODE_ENV']!;
    expect(changed['value'], 'staging');
    expect(changed['is_buildtime'], isTrue, reason: 'the rest is left alone');

    await t.press('Lock');
    await t.press('Lock');
    expect((await envs(t, path))['NODE_ENV']!['is_shown_once'], isTrue);
    expect(find.text('Locked. It can be replaced.'), findsOneWidget);

    await t.press('Delete');
    await t.agree('NODE_ENV');
    expect((await envs(t, path)).containsKey('NODE_ENV'), isFalse);

    await t.pressIn('Environment variables', 'Add');
    await t.tapText('New variable');
    await t.type('Name', 'bad name!');
    await t.press('Add');
    expect(find.textContaining('Start with a letter'), findsOneWidget);
    await t.type('Name', 'PORT');
    await t.type('Value', '3000');
    await t.toggle('Build time');
    await t.press('Add');
    final added = (await envs(t, path))['PORT']!;
    expect(added['value'], '3000');
    expect(added['is_buildtime'], isFalse);
  });

  appTest('preview variables are apart, and a name that exists shows an error', (t) async {
    await t.open(Routes.application(shop, tab: 'environment'));
    await t.tapText('Preview');
    await t.pressIn('Environment variables', 'Add');
    await t.tapText('New variable');
    await t.type('Name', 'NODE_ENV');
    await t.press('Add');
    expect(find.textContaining('already exists'), findsOneWidget);
    await t.type('Name', 'ONLY_PREVIEW');
    await t.press('Add');
    expect((await envs(t, '/applications/$shop', preview: true)).keys, contains('ONLY_PREVIEW'));
    expect((await envs(t, '/applications/$shop')).keys, isNot(contains('ONLY_PREVIEW')));
  });

  appTest('edits all variables as text, after showing what changes', (t) async {
    final path = '/databases/$postgres';
    await t.open(Routes.database(postgres, tab: 'environment'));
    await t.press('Edit as text');
    final box = find.byType(EditableText).last;
    expect(t.tester.widget<EditableText>(box).controller.text, contains('TZ=UTC'));
    await t.tester.enterText(box, 'broken');
    await t.press('Review');
    expect(find.text('Line 1 has no = sign.'), findsOneWidget);
    await t.tester.enterText(box, "NEW='one\ntwo'");
    await t.press('Review');
    expect(find.text('Add 1 variable'), findsOneWidget);
    expect(find.text('Delete 1 variable'), findsOneWidget);
    expect((await envs(t, path)).keys, ['TZ'], reason: 'nothing is saved before the review is accepted');
    await t.press('Save');
    final now = await envs(t, path);
    expect(now.keys, ['NEW']);
    expect(now['NEW']!['value'], 'one\ntwo');
    expect(now['NEW']!['is_multiline'], isTrue);
  });

  appTest('uses a shared variable', (t) async {
    await t.open(Routes.service(wiki, tab: 'environment'));
    await t.pressIn('Environment variables', 'Add');
    await t.tapText('Use a shared variable');
    await t.tapText('SUPPORT_EMAIL');
    await t.press('Add');
    expect((await envs(t, '/services/$wiki'))['SUPPORT_EMAIL']!['value'], '{{team.SUPPORT_EMAIL}}');
  });

  appTest('a token without secrets sees names only', (t) async {
    await t.open(Routes.application(shop, tab: 'environment'), token: MockCoolify.readToken);
    await t.tapText('NODE_ENV');
    expect(find.text('Hidden from this token.'), findsOneWidget);
    await t.pressIn('Environment variables', 'Edit');
    await t.type('Comment', 'x');
    await t.press('Save');
    expect(find.byType(SheetBody), findsOneWidget, reason: 'the form stays open with the error');
    expect(find.byType(Callout), findsWidgets);
  });

  appTest('connects a secret manager and adds its keys', (t) async {
    final path = '/databases/$postgres';
    await t.open('/more/secret-managers');
    expect(find.text('Example secrets'), findsOneWidget);
    await t.go('/more/secret-managers$path');
    await t.press('Connect');
    await t.type('Project', 'shop');
    await t.press('Connect');
    final link = await t.ask((api) => api.getObject('$path/secret-manager'));
    expect(link['linked'], isTrue);
    expect(link['settings'], {'project': 'shop'});
    await t.press('Browse keys');
    await t.press('Add');
    expect(find.text('Added'), findsOneWidget);
    await t.icon('Close');
    await t.press('Import all keys');
    await t.press('Import');
    expect((await envs(t, path)).length, 5);
    await t.press('Remove');
    await t.press('Remove');
    expect((await t.ask((api) => api.getObject('$path/secret-manager')))['linked'], isFalse);
  });
}
