import 'support.dart';

void main() {
  final volume = '/applications/$shop/storages/${id('volumestorefront')}';
  final file = '/applications/$shop/storages/${id('filestorefront')}';
  Future<List<Map<String, dynamic>>> files(T t, [String? path]) async =>
      (await t.ask((api) => api.getObject('${path ?? '/applications/$shop'}/storages'))).objects('file_storages');

  appTest('lists storages and adds a file and a volume', (t) async {
    await t.open(Routes.application(shop, tab: 'storage'));
    for (final title in ['Volumes', 'Files', 'Directories']) {
      expect(find.text(title), findsOneWidget);
    }
    await t.press('Add storage');
    await t.tapText('File');
    await t.type('Destination path', 'no-slash');
    await t.press('Add');
    expect(find.text('Start with /'), findsOneWidget);
    await t.type('Destination path', '/app/new.txt');
    await t.type('Content', 'hello');
    await t.press('Add');
    expect((await files(t)).map((f) => f['mount_path']), contains('/app/new.txt'));

    await t.go(Routes.service(wiki, tab: 'storage'));
    await t.press('Add storage');
    await t.tapText('Volume');
    await t.type('Name', 'extra');
    await t.type('Destination path', '/extra');
    await t.press('Add');
    final j = await t.ask((api) => api.getObject('/services/$wiki/storages'));
    expect(j.objects('persistent_storages').map((v) => v['mount_path']), contains('/extra'));
  });

  appTest('edits a file, and deletes it', (t) async {
    await t.open(Routes.application(shop, tab: 'storage'));
    await t.tapText('/app/public/robots.txt');
    await t.pressIn('Content', 'Edit');
    await t.type('Content', 'User-agent: none');
    await t.press('Save');
    expect((await files(t)).firstWhere((f) => f['uuid'] == id('filestorefront'))['content'], 'User-agent: none');
    await t.reveal(find.text('Delete file'));
    await t.press('Delete file');
    await t.agree('/app/public/robots.txt');
    expect((await files(t)).any((f) => f['uuid'] == id('filestorefront')), isFalse);
    expect(find.text('Directories'), findsOneWidget, reason: 'back on the list');
  });

  appTest('hides file content from a token without secrets', (t) async {
    await t.open(file, token: MockCoolify.readToken);
    expect(find.textContaining('read:sensitive'), findsOneWidget);
  });

  appTest('runs, replaces and deletes a volume backup', (t) async {
    await t.open(volume);
    expect(find.textContaining("doesn't send its settings"), findsOneWidget);
    expect(find.text('Success'), findsWidgets);
    Future<Map<String, dynamic>> runs() => t.ask((api) => api.getObject('$volume/backups/executions'));
    await t.press('Back up now');
    expect((await runs())['total'], 7);

    await t.press('Replace');
    await t.pick('How often', 'Every Sunday at 00:00');
    await t.toggle('Save to S3 storage');
    await t.press('Save');
    expect(find.text('Choose at least one S3 storage.'), findsOneWidget);
    await t.toggle('Save to S3 storage');
    await t.press('Save');
    expect(find.text('Every Sunday at 00:00'), findsOneWidget, reason: 'what was saved is shown');

    await t.press('Delete schedule');
    await t.agree('$shop-uploads');
    expect(find.text('No backups'), findsOneWidget);
    await t.press('Set up');
    await t.press('Save');
    expect(find.text('No backups yet'), findsOneWidget);
  });

  appTest('adds, edits, runs, turns off and deletes a task', (t) async {
    final path = '/applications/$shop/scheduled-tasks';
    Future<Map<String, dynamic>?> task(String name) async =>
        (await t.ask((api) => api.getList(path))).where((x) => x['name'] == name).firstOrNull;
    await t.open(Routes.application(shop, tab: 'tasks'));
    await t.press('Add');
    await t.type('Name', 'Ping');
    await t.type('Command', 'echo hi');
    await t.pick('How often', 'Another time');
    await t.type('Cron expression', 'sometimes');
    await t.press('Add');
    expect(find.textContaining('Invalid cron'), findsOneWidget);
    await t.pick('How often', 'Every hour');
    await t.press('Add');
    expect((await task('Ping'))!['command'], 'echo hi');
    expect((await task('Ping'))!['frequency'], 'hourly');
    expect(find.text('Every hour'), findsWidgets, reason: 'the list says it in words');

    await t.tapText('Clear expired carts');
    await t.press('Edit');
    await t.type('Timeout', '60');
    await t.press('Save');
    await t.press('Turn off');
    final now = (await task('Clear expired carts'))!;
    expect(now['timeout'], 60);
    expect(now['enabled'], isFalse);

    await t.press('Run now');
    expect((await t.ask((api) => api.getList('$path/${id('taskcache')}/executions'))).length, 13);
    await settle(t.tester, rounds: 20);
    await t.reveal(find.text('Failed'));
    await t.tapText('Failed');
    expect(find.textContaining('ECONNREFUSED'), findsOneWidget);
    await t.icon('Close');
    await t.reveal(find.text('Delete task').last);
    await t.press('Delete task');
    await t.agree('Clear expired carts');
    expect(await task('Clear expired carts'), isNull);
  });
}
