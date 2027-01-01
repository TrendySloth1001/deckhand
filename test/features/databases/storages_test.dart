import 'package:deckhand/core/router.dart';
import 'package:deckhand/features/databases/routes.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/mock/mock_coolify.dart';
import 'support.dart';

final _backups = uid('storagebackups'), _archive = uid('storagearchive');

void main() {
  appTest('lists storages and adds one', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.settings('storages'));
    expect(find.text('Example backups'), findsOneWidget);
    expect(find.text('Not usable'), findsOneWidget);
    await tap(tester, find.byTooltip('Add storage'));
    await tap(tester, find.text('S3'));
    await type(tester, 'Name', 'Second copy');
    await type(tester, 'Endpoint', 'ftp://wrong');
    await type(tester, 'Bucket', 'second');
    await type(tester, 'Access key', 'FAKE-key');
    await type(tester, 'Secret key', 'FAKE-secret');
    await tap(tester, button('Save and check'));
    expect(find.textContaining('Enter an address like'), findsOneWidget);
    await type(tester, 'Endpoint', 'https://s3.example.com');
    await tap(tester, button('Save and check'), rounds: 20);
    final made = (await call(tester, mock, '/s3-storages') as List).last;
    expect((made['name'], made['bucket'], made['region']), ('Second copy', 'second', 'us-east-1'));
    expect(made['is_usable'], isTrue, reason: 'it was checked right away');
    expect(find.text('Second copy'), findsOneWidget);
  });

  appTest('an SFTP storage logs in with a private key that is not for Git', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.settings('storages'));
    await tap(tester, find.byTooltip('Add storage'));
    await tap(tester, find.text('SFTP'));
    await type(tester, 'Name', 'Box');
    await type(tester, 'Address', 'sftp://backup.example.com:23/home');
    await type(tester, 'Username', 'backup');
    await tap(tester, find.text('Choose'));
    expect(find.text('example-deployer app key'), findsNothing);
    await tap(tester, find.text('apps-main key'));
    await tap(tester, button('Save and check'), rounds: 20);
    final made = (await call(tester, mock, '/s3-storages') as List).last;
    expect((made['type'], made['private_key_uuid']), ('sftp', uid('keymain')));
  });

  appTest('going from a key to a password needs the password', (tester) async {
    final mock = await startMock(tester);
    final made = await call(
      tester,
      mock,
      '/s3-storages',
      method: 'POST',
      body: {
        'type': 'sftp',
        'name': 'Box',
        'endpoint': 'sftp://backup.example.com:23/home',
        'key': 'backup',
        'private_key_uuid': uid('keymain'),
      },
    );
    await open(tester, mock, DatabaseRoutes.storage('${made['uuid']}'));
    await tap(tester, editOf('Details'));
    await tap(tester, find.text('Private key').last);
    await tap(tester, find.text('Password').last);
    await tap(tester, button('Save'));
    expect(find.text('Password is needed.'), findsOneWidget);
    await type(tester, 'Password', 'FAKE-password');
    await tap(tester, button('Save'));
    final after = await call(tester, mock, '/s3-storages/${made['uuid']}');
    expect((after['private_key_uuid'], after['secret']), (null, 'FAKE-password'));
  });

  appTest('the form with the saved login opens only after the phone confirms', (tester) async {
    final mock = await startMock(tester);
    final lock = watchLock(await open(tester, mock, DatabaseRoutes.storage(_backups)))..allow = false;
    await tap(tester, editOf('Details'));
    expect((lock.asked, find.text('Edit storage').evaluate().length), (1, 0));
    lock.allow = true;
    await tap(tester, editOf('Details'));
    expect(find.text('Edit storage'), findsOneWidget);
    await tap(tester, button('Cancel'));
  });

  appTest('the pretend server takes the four kinds of storage that Coolify has', (tester) async {
    final mock = await startMock(tester);
    for (final (type, endpoint) in [
      ('ftps', 'ftps://backup.example.com:21/home'),
      ('webdav', 'https://cloud.example.com/dav'),
      ('azure', 'https://azure.example.com'),
    ]) {
      final made = await call(
        tester,
        mock,
        '/s3-storages',
        method: 'POST',
        body: {'type': type, 'name': 'Copy', 'endpoint': endpoint, 'key': 'backup', 'secret': 'FAKE'},
      );
      expect(made['uuid'], type == 'azure' ? isNull : isNotNull, reason: type);
    }
  });

  appTest('shows, edits, checks and deletes a storage', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, DatabaseRoutes.storage(_backups));
    expect(find.text('shop-postgres'), findsOneWidget, reason: 'who copies here');
    expect(find.textContaining('FAKE-secret-key'), findsNothing);
    await tap(tester, editOf('Details'));
    await type(tester, 'Region', 'eu-example-2');
    await type(tester, 'Secret key', '');
    await tap(tester, button('Save'));
    final after = await call(tester, mock, '/s3-storages/$_backups');
    expect((after['region'], after['secret']), ('eu-example-2', 'FAKE-secret-key'));

    await tap(tester, button('Delete storage'));
    await typeName(tester, 'Example backups');
    await tap(tester, button('Delete').last);
    expect(await call(tester, mock, '/s3-storages'), hasLength(1));
  });

  appTest('a failed check says why', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, DatabaseRoutes.storage(_archive));
    await tap(tester, button('Check connection'));
    expect(find.textContaining('access key does not exist'), findsOneWidget);
  });

  appTest('a token that may not write gets told so', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, DatabaseRoutes.storage(_backups), token: MockCoolify.readToken);
    expect(find.text("Hidden. Your token can't read secrets."), findsWidgets);
    await tap(tester, button('Check connection'));
    expect(find.textContaining('permission'), findsWidgets);
  });

  for (final shape in shapes) {
    appTest('storages draw at ${shape.$1.width.toInt()} wide, text ${shape.$2}, ${shape.$3.name}', (tester) async {
      final mock = await startMock(tester);
      await open(tester, mock, Routes.settings('storages'), shape: shape);
      await tap(tester, find.byTooltip('Add storage'));
      await tap(tester, find.text('SFTP'));
      await tap(tester, button('Cancel'));
      await open(tester, mock, DatabaseRoutes.storage(_backups), shape: shape);
      await scrollThrough(tester);
    });
  }
}
