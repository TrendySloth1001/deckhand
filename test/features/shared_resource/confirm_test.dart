import 'support.dart';

/// What the phone's owner has to agree to. Each test first says no, and nothing may happen then.
void main() {
  appTest('a mounted file is hidden, and asks before it is shown or edited', (t) async {
    final asked = await t.openAsked('/applications/$shop/storages/${id('filestorefront')}');
    expect(find.textContaining('User-agent'), findsNothing);
    await t.icon('Show Content');
    await t.press('Edit');
    expect(asked.reasons.length, 2);
    expect(find.textContaining('User-agent'), findsNothing);
    asked.yes = true;
    await t.icon('Show Content');
    expect(find.textContaining('User-agent'), findsOneWidget);
  });

  appTest('a task asks before it is added, run, or shows what it printed', (t) async {
    final path = '/applications/$shop/scheduled-tasks';
    final asked = await t.openAsked(Routes.application(shop, tab: 'tasks'));
    await t.press('Add');
    await t.type('Name', 'Ping');
    await t.type('Command', 'env');
    await t.press('Add');
    expect(find.text('Nothing was added.'), findsOneWidget);
    expect((await t.ask((api) => api.getList(path))).map((x) => x['name']), isNot(contains('Ping')));
    asked.yes = true;
    await t.press('Add');
    expect((await t.ask((api) => api.getList(path))).map((x) => x['name']), contains('Ping'));

    asked.yes = false;
    Future<int> runs() async => (await t.ask((api) => api.getList('$path/${id('taskcache')}/executions'))).length;
    final before = await runs();
    await t.tapText('Clear expired carts');
    await t.press('Run now');
    expect(await runs(), before);
    await t.reveal(find.text('Failed'));
    await t.tapText('Failed');
    expect(find.byType(SheetBody), findsNothing);
    await t.reveal(find.text('Configuration'));
  });

  appTest('a changed command asks, a changed name does not', (t) async {
    final asked = await t.openAsked('/applications/$shop/tasks/${id('taskcache')}');
    await t.press('Edit');
    await t.type('Name', 'Carts');
    await t.press('Save');
    expect(asked.reasons, isEmpty);
    await t.press('Edit');
    await t.type('Command', 'env');
    await t.press('Save');
    expect(find.text('Not saved.'), findsOneWidget);
    final task = (await t.ask(
      (api) => api.getList('/applications/$shop/scheduled-tasks'),
    )).firstWhere((x) => x['uuid'] == id('taskcache'));
    expect(task['name'], 'Carts');
    expect(task['command'], isNot('env'));
  });

  appTest('deleting variables from the text asks again', (t) async {
    final asked = await t.openAsked(Routes.database(postgres, tab: 'environment'), yes: true);
    await t.press('Edit as text');
    await t.tester.enterText(find.byType(EditableText).last, '# nothing');
    await t.press('Review');
    asked.yes = false;
    await t.press('Save');
    expect(asked.reasons.last, 'Delete 1 variable');
    expect(await t.ask((api) => api.getList('/databases/$postgres/envs')), isNotEmpty);
  });

  appTest('deleting a DNS record asks, letting go of it does not', (t) async {
    final asked = await t.openAsked('/more/dns/services/$wiki');
    Future<int> records() async => [
      for (final h in (await t.ask((api) => api.getObject('/services/$wiki/dns'))).objects('hostnames'))
        ...h.objects('records'),
    ].length;
    final before = await records();
    await t.press('Stop managing');
    await t.toggle('Also delete the record');
    await t.press('Stop managing');
    expect(asked.reasons, hasLength(1));
    expect(await records(), before);
    await t.press('Stop managing');
    await t.press('Stop managing');
    expect(asked.reasons, hasLength(1));
    expect(await records(), before - 1);
  });

  appTest('removing the secret manager asks', (t) async {
    final path = '/databases/$postgres';
    final asked = await t.openAsked('/more/secret-managers$path');
    await t.press('Connect');
    await t.type('Project', 'shop');
    await t.press('Connect');
    await t.press('Remove');
    await t.press('Remove');
    expect(asked.reasons, ['Remove the secret manager']);
    expect((await t.ask((api) => api.getObject('$path/secret-manager')))['linked'], isTrue);
  });
}
