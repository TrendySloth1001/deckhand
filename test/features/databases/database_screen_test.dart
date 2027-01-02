import 'dart:convert';

import 'package:deckhand/core/router.dart';
import 'package:deckhand/features/databases/widgets/database_actions.dart';
import 'package:deckhand/features/shared_resource/shared_resource.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/mock/mock_coolify.dart';
import '../../support/app.dart';
import 'support.dart';

final _postgres = uid('dbshoppostgres'), _mysql = uid('dbstagingmysql'), _redis = uid('dbshopredis');

void main() {
  appTest('shows a database and every tab of it', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.database(_postgres));
    expect(find.text('shop-postgres'), findsWidgets);
    expect(find.text('Open to the internet'), findsOneWidget);
    expect(find.textContaining('FAKE-postgres-password'), findsNothing);

    await tap(tester, find.byTooltip('Show Internal address'));
    expect(find.textContaining('FAKE-postgres-password'), findsOneWidget);

    for (final (tab, type) in [
      ('Logs', RuntimeLogsView),
      ('Environment', EnvVarsSection),
      ('Storage', StoragesSection),
      ('Containers', ContainersSection),
      ('Manage', TagsSection),
    ]) {
      await openTab(tester, tab);
      expect(find.byType(type), findsOneWidget, reason: tab);
    }
    await openTab(tester, 'Settings');
    expect(find.text('Credentials'), findsOneWidget);
    expect(find.byType(TextField), findsNothing, reason: 'settings never open as a form');
    await openTab(tester, 'Backups');
    expect(find.text('Every day at 02:00'), findsOneWidget);
  });

  appTest('links to the problems found in the image', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.database(_postgres));
    await tester.scrollUntilVisible(find.text('Vulnerabilities'), 200, scrollable: find.byType(Scrollable).first);
    await tap(tester, find.text('Vulnerabilities'));
    expect(find.text('This page is not here'), findsNothing);
    expect(find.text('Connection'), findsNothing);
  });

  appTest('a memory store has no backups, and a link to its tab shows the overview', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.database(_redis, tab: 'backups'));
    expect(find.text('Backups'), findsNothing);
    expect(find.text('Connection'), findsOneWidget);
  });

  appTest('starts, restarts and stops', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.database(_mysql));
    await tap(tester, button('Start'), rounds: 30);
    expect('${(await call(tester, mock, '/databases/$_mysql'))['status']}', startsWith('running'));

    await tester.pump(const Duration(seconds: 16));
    await settle(tester);
    await tap(tester, button('Restart'));
    expect(find.text('Restart staging-mysql?'), findsOneWidget);
    await tap(tester, button('Restart').last, rounds: 30);
    final events = await call(tester, mock, '/audit-events');
    expect('$events', contains('api.database.restarted'));

    await tester.pump(const Duration(seconds: 16));
    await settle(tester);
    await tap(tester, button('Stop'));
    await tap(tester, button('Stop').last, rounds: 30);
    expect('${(await call(tester, mock, '/databases/$_mysql'))['status']}', startsWith('exited'));
  });

  appTest('public access warns first, and refuses a bad or taken port', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.database(_redis));
    await tap(tester, button('Make public'));
    await type(tester, 'Public port', '80');
    await tap(tester, button('Continue'));
    expect(find.text('Use a port from 1024 to 65535.'), findsOneWidget);

    await type(tester, 'Public port', '54320');
    await tap(tester, button('Continue'));
    expect(find.text('Open to the internet?'), findsOneWidget);
    await tap(tester, button('Cancel').last);
    expect((await call(tester, mock, '/databases/$_redis'))['is_public'], isFalse);
    expect(find.text('Nothing was saved.'), findsOneWidget);

    await tap(tester, button('Continue'));
    await tap(tester, button('Make public').last);
    expect(find.textContaining('already used'), findsOneWidget);

    await type(tester, 'Public port', '56379');
    await tap(tester, button('Continue'));
    await tap(tester, button('Make public').last, rounds: 20);
    final after = await call(tester, mock, '/databases/$_redis');
    expect((after['is_public'], after['public_port']), (true, 56379));

    await tap(tester, button('Make private'));
    await tap(tester, button('Make private').last, rounds: 20);
    expect((await call(tester, mock, '/databases/$_redis'))['is_public'], isFalse);
  });

  appTest('without the fingerprint a database stays private', (tester) async {
    final mock = await startMock(tester);
    final auth = watchLock(await open(tester, mock, Routes.database(_redis)))..allow = false;
    await tap(tester, button('Make public'));
    await type(tester, 'Public port', '56379');
    await tap(tester, button('Continue'));
    await tap(tester, button('Make public').last, rounds: 20);
    expect(auth.asked, 1);
    expect((await call(tester, mock, '/databases/$_redis'))['is_public'], isFalse);
  });

  appTest('edits settings, and sends a configuration file that arrives as written', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.database(_postgres, tab: 'settings'));
    await tap(tester, editOf('General'));
    await type(tester, 'Description', 'Orders only');
    await tap(tester, button('Save'));
    await tap(tester, editOf('Resource limits'));
    await type(tester, 'Maximum memory', '3g');
    await tap(tester, button('Save'));
    await tap(tester, editOf('Configuration'));
    await type(tester, 'Custom configuration', 'max_connections = 50\n# é');
    await tap(tester, button('Save'));
    final after = await call(tester, mock, '/databases/$_postgres');
    expect(after['description'], 'Orders only');
    expect(after['limits_memory'], '3g');
    expect(after['postgres_conf'], 'max_connections = 50\n# é');
    expect(find.text('3g'), findsOneWidget);
  });

  appTest('the health check is saved', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.database(_postgres, tab: 'settings'));
    await tap(tester, editOf('Health check'));
    await type(tester, 'Interval', '30');
    await tap(tester, button('Save'));
    expect((await call(tester, mock, '/databases/$_postgres'))['health_check_interval'], 30);
  });

  appTest('a configuration file is shown and edited only after the phone confirms', (tester) async {
    final mock = await startMock(tester);
    await call(
      tester,
      mock,
      '/databases/$_redis',
      method: 'PATCH',
      body: {'redis_conf': base64.encode(utf8.encode('requirepass FAKE-in-file'))},
    );
    final lock = watchLock(await open(tester, mock, Routes.database(_redis, tab: 'settings')))..allow = false;
    expect(find.textContaining('FAKE-in-file'), findsNothing);
    await tap(tester, find.byTooltip('Show Custom configuration'));
    await tap(tester, editOf('Configuration'));
    expect(lock.asked, 2);
    expect(find.textContaining('FAKE-in-file'), findsNothing);
    lock.allow = true;
    await tap(tester, find.byTooltip('Show Custom configuration'));
    expect(find.textContaining('FAKE-in-file'), findsOneWidget);
  });

  appTest('the header says where it is, and the pinned buttons have only words', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.database(_postgres));
    final header = find.byType(DatabaseStatusLine);
    expect(find.descendant(of: header, matching: find.textContaining(' / ')), findsOneWidget);
    final bar = tester.widget<ActionBar>(find.byType(ActionBar));
    expect(
      [for (final b in bar.buttons) (b.label, b.icon, b.kind)],
      [('Restart', null, ButtonKind.normal), ('Stop', null, ButtonKind.danger)],
    );
  });

  appTest('changing a password warns first', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.database(_postgres, tab: 'settings'));
    await tap(tester, editOf('Credentials'));
    await type(tester, 'Password', 'FAKE-new-password');
    await tap(tester, button('Save'));
    expect(find.text('Change the password here?'), findsOneWidget);
    expect((await call(tester, mock, '/databases/$_postgres'))['postgres_password'], 'FAKE-postgres-password');
    await tap(tester, button('Save anyway'));
    expect((await call(tester, mock, '/databases/$_postgres'))['postgres_password'], 'FAKE-new-password');
  });

  appTest('a token without secrets gets an explanation, not a broken screen', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.database(_postgres), token: MockCoolify.readToken);
    expect(find.text("Hidden. Your token can't read secrets."), findsWidgets);
    await openTab(tester, 'Settings');
    expect(editOf('Configuration'), findsNothing);
    await tap(tester, editOf('General'));
    await type(tester, 'Description', 'No');
    await tap(tester, button('Save'));
    expect(find.textContaining('permission'), findsWidgets);
  });

  appTest('a database that is gone can be tried again', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.database('nope'));
    expect(find.text('Not found'), findsOneWidget);
    expect(button('Try again'), findsOneWidget);
  });

  for (final (size, scale, brightness) in shapes) {
    appTest('draws at ${size.width.toInt()} wide, text $scale, ${brightness.name}', (tester) async {
      final mock = await startMock(tester);
      await call(
        tester,
        mock,
        '/databases/$_postgres',
        method: 'PATCH',
        body: {'name': 'a-very-long-database-name-that-goes-on-and-on-and-never-seems-to-end'},
      );
      for (final tab in ['overview', 'settings', 'backups']) {
        await open(tester, mock, Routes.database(_postgres, tab: tab), shape: (size, scale, brightness));
        await scrollThrough(tester);
      }
      for (final name in ['dbstagingmysql', 'dbtoolsmongo', 'dbreportsclickhouse']) {
        await open(tester, mock, Routes.database(uid(name), tab: 'settings'), shape: (size, scale, brightness));
        await scrollThrough(tester);
      }
    });
  }
}
