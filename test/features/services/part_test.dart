import 'package:deckhand/core/router.dart';
import 'package:deckhand/features/services/data/part_fields.dart';
import 'package:deckhand/features/services/data/restore.dart';
import 'package:deckhand/features/services/data/service.dart';
import 'package:deckhand/features/services/screens/part_restore_tab.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app.dart';
import 'support.dart';

void main() {
  test('domains are turned into what the API wants', () {
    expect(domainChanges({'url': 'https://a.example.com\n https://b.example.com:80 \n'}), {
      'url': 'https://a.example.com,https://b.example.com:80',
    });
    expect(domainChanges({'url': null, 'noindex_domains': null}), {'url': null, 'noindex_domains': <String>[]});
  });

  test('restore only offers what the database can use', () {
    List<String> keys(String source, DatabaseEngine e) => [for (final f in restoreFields(source, e, const [])) f.key];
    expect(keys('upload', DatabaseEngine.postgres), ['dump_all', 'replace_existing', 'keep_owners']);
    expect(keys('s3', DatabaseEngine.mysql), ['s3_storage_uuid', 'path', 'dump_all', 'restore_mysql_users']);
    expect(DatabaseEngine.of('docker.io/valkey:8'), DatabaseEngine.cache);
  });

  appTest('an application saves its details and its domains', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, web);
    expect(find.byType(TextField), findsNothing);
    await edit(tester, 'Details');
    await fill(tester, 'Name', 'Handbook');
    await press(tester, 'Save');
    expect(find.text('Handbook'), findsWidgets);

    await edit(tester, 'Domains');
    await fill(tester, 'Domains', 'wiki.example.com');
    await press(tester, 'Save');
    expect(find.textContaining('is not a full address'), findsOneWidget);
    await fill(tester, 'Domains', 'https://wiki.example.com\nhttps://docs.example.com');
    await press(tester, 'Save');
    final now = await read(tester, mock, web);
    expect(now['human_name'], 'Handbook');
    expect(now['fqdn'], 'https://wiki.example.com,https://docs.example.com');
  });

  appTest('a domain in use is explained, and can be forced', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, web);
    await edit(tester, 'Domains');
    await fill(tester, 'Domains', 'https://queue.example.com');
    await press(tester, 'Save');
    expect(find.text('Domain already in use'), findsOneWidget);
    expect(find.textContaining('queue.example.com is used by job-queue'), findsOneWidget);
    await press(tester, 'Cancel');
    expect(find.textContaining('Not saved.'), findsOneWidget);
    expect((await read(tester, mock, web))['fqdn'], 'https://wiki.example.com');
    await press(tester, 'Save');
    await press(tester, 'Save anyway');
    expect((await read(tester, mock, web))['fqdn'], 'https://queue.example.com');
  });

  appTest('a database is made public, with the server explaining a missing port', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, postgres);
    await edit(tester, 'Public access');
    await tester.tap(find.byType(Switch));
    await tester.pump();
    await press(tester, 'Save');
    expect(find.text('A public port is required when the database is public.'), findsOneWidget);
    await fill(tester, 'Public port', '70000');
    await press(tester, 'Save');
    expect(find.text('Use a port from 1 to 65535.'), findsOneWidget);
    await fill(tester, 'Public port', '5433');
    await press(tester, 'Save');
    final now = await read(tester, mock, postgres);
    expect((now['is_public'], now['public_port']), (true, 5433));
  });

  appTest('one part stops and starts without the others', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, redis);
    await press(tester, 'Stop');
    await press(tester, 'Stop');
    await settle(tester, rounds: 30);
    expect((await read(tester, mock, redis))['status'], startsWith('exited'));
    expect((await read(tester, mock, postgres))['status'], startsWith('running'));
    await open(tester, mock, redis);
    await press(tester, 'Start');
    await settle(tester, rounds: 30);
    expect((await read(tester, mock, redis))['status'], startsWith('running'));
  });

  appTest('a backup on the server is restored after asking', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, '$postgres?tab=restore');
    await press(tester, 'Restore a backup');
    await pressText(tester, 'On the server');
    await fill(tester, 'File path *', '/home/user/backup.sql.gz');
    await press(tester, 'Continue');
    await press(tester, 'Restore');
    expect(find.text('Last restore'), findsOneWidget);
    for (var i = 0; i < 4 && find.text('Restored').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
    }
    expect(find.text('Restored'), findsOneWidget);
    expect(find.textContaining('Import finished.'), findsOneWidget);
  });

  appTest('a large file goes up in pieces, and a wrong size is an error', (tester) async {
    final mock = await startMock(tester);
    final container = await open(tester, mock, '$postgres?tab=restore');
    final key = PartKey(service: wiki, uuid: id('subwikipostgres'), database: true);
    final job = restoreProvider(key);
    BackupFile file(int size) => BackupFile(
      name: 'dump.sql',
      size: size,
      read: () => Stream.fromIterable([for (var i = 0; i < 3; i++) List.filled(4000000, 65)]),
    );
    final seen = <double>[];
    container.listen(job, (_, s) => seen.add(s.uploading ?? -1));
    container.read(job.notifier).start({'source': 'upload'}, file: file(12000000));
    await settle(tester, rounds: 40);
    expect(container.read(job).error, isNull);
    expect(container.read(job).runId, isNotNull);
    expect(seen.where((p) => p > 0 && p < 1), isNotEmpty);
    container.read(job.notifier).start({'source': 'upload'}, file: file(13000000));
    await settle(tester, rounds: 40);
    expect(container.read(job).error, isNotNull);
    expect(find.text('The restore did not start'), findsOneWidget);
  });

  appTest('redis says that it cannot be restored', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, '$redis?tab=restore');
    expect(find.text('Restore is not supported'), findsOneWidget);
    expect(find.widgetWithText(AppButton, 'Restore a backup'), findsNothing);
    expect(Routes.service(wiki), startsWith('/services/'));
  });
}
