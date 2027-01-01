import 'dart:convert';
import 'dart:typed_data';

import 'package:deckhand/core/router.dart';
import 'package:deckhand/features/databases/routes.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/mock/mock_coolify.dart';
import '../../support/app.dart';
import 'support.dart';

final _postgres = uid('dbshoppostgres'), _nightly = uid('backupnightly');

final class _PhoneFile extends PlatformFile {
  _PhoneFile(this.name, this._content);
  @override
  final String name;
  final String _content;
  Uint8List get _bytes => utf8.encode(_content);
  @override
  Uri get uri => Uri.parse('content://files/$name');
  @override
  Never get xFile => throw UnimplementedError();
  @override
  int? lengthSync() => _bytes.length;
  @override
  Future<int?> length() async => _bytes.length;
  @override
  Future<Uint8List> readAsBytes() async => _bytes;
  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(_bytes);
}

class _PhonePicker extends FilePickerPlatform {
  _PhonePicker(this.file);
  final PlatformFile file;
  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => file;
}

Future<Map<String, dynamic>> _schedule(WidgetTester tester, MockCoolify mock, [String? uuid]) async {
  final all = await call(tester, mock, '/databases/$_postgres/backups') as List;
  return Map<String, dynamic>.from(all.firstWhere((s) => s['uuid'] == (uuid ?? _nightly)) as Map);
}

void main() {
  appTest('creates a schedule that copies to a storage', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.database(uid('dbstagingmysql'), tab: 'backups'));
    expect(find.text('No backups yet'), findsOneWidget);
    await tap(tester, button('Add'));
    await tap(tester, find.text('Every day at 00:00'));
    await tap(tester, find.text('Another time'));
    await type(tester, 'Cron expression', 'whenever');
    await tap(tester, button('Create'));
    expect(find.textContaining('Invalid cron expression'), findsWidgets);
    await type(tester, 'Cron expression', '30 3 * * 1');
    await tap(tester, find.text('Nowhere, only keep it on the server'));
    await tap(tester, find.text('Example backups'));
    await tap(tester, button('Create'));
    final made = (await call(tester, mock, '/databases/${uid('dbstagingmysql')}/backups') as List).single;
    expect(made['frequency'], '30 3 * * 1');
    expect(made['save_s3'], isTrue);
    expect(made['s3_storage_uuids'], [uid('storagebackups')]);
    expect(find.text('Every Monday at 03:30'), findsOneWidget);
  });

  appTest('edits a schedule, its copies and how long backups are kept', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, DatabaseRoutes.backup(_postgres, _nightly));
    await tap(tester, editOf('Schedule'));
    await tap(tester, find.text('Every day at 02:00').last);
    await tap(tester, find.text('Every hour'));
    await type(tester, 'Timeout', '5');
    await tap(tester, button('Save'));
    expect(find.text('Use 60 to 36000 seconds.'), findsOneWidget);
    await type(tester, 'Timeout', '600');
    await tap(tester, button('Save'));

    await tap(tester, editOf('Retention'));
    await type(tester, 'On the server: days to keep', '14');
    await tap(tester, button('Save'));

    await tap(tester, editOf('Copies in storage'));
    await tap(tester, find.text('Old archive'));
    await tap(tester, find.text('Delete from the server after copying'));
    await tap(tester, button('Save'));
    var after = await _schedule(tester, mock);
    expect((after['frequency'], after['timeout']), ('hourly', 600));
    expect(after['database_backup_retention_days_locally'], 14);
    expect(after['s3_storage_uuids'], [uid('storagebackups'), uid('storagearchive')]);
    expect(after['disable_local_backup'], isTrue);

    await tap(tester, button('Turn off'));
    after = await _schedule(tester, mock);
    expect(after['enabled'], isFalse);
  });

  appTest('backs up now, shows why one failed, and deletes one', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, DatabaseRoutes.backup(_postgres, _nightly));
    final before = (await _schedule(tester, mock))['executions'] as List;
    await tap(tester, button('Run now'));
    expect((await _schedule(tester, mock))['executions'], hasLength(before.length + 1));

    await tester.scrollUntilVisible(find.textContaining('Backups ('), 200, scrollable: find.byType(Scrollable).first);
    await tap(tester, find.text('Failed'));
    expect(find.text('Message'), findsOneWidget);
    await tap(tester, button('Delete backup'));
    expect(tester.widget<AppButton>(button('Delete').last).onPressed, isNull, reason: 'the name comes first');
    await typeName(tester, 'shop-postgres');
    await tap(tester, button('Delete').last);
    expect((await _schedule(tester, mock))['executions'], hasLength(before.length));
  });

  appTest('deletes a schedule', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.database(_postgres, tab: 'backups'));
    await tap(tester, find.text('Every Sunday at 00:00'));
    expect(find.textContaining('This schedule is off'), findsOneWidget);
    await tester.scrollUntilVisible(button('Delete schedule'), 300, scrollable: find.byType(Scrollable).first);
    await tap(tester, button('Delete schedule'));
    await typeName(tester, 'shop-postgres');
    await tap(tester, button('Delete').last, rounds: 20);
    expect(await call(tester, mock, '/databases/$_postgres/backups'), hasLength(1));
    expect(find.text('Schedules'), findsOneWidget, reason: 'it goes back to the list');
  });

  appTest('restores from a file on the server, after the name is typed', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.database(_postgres, tab: 'backups'));
    await tap(tester, button('Restore a backup'));
    await tap(tester, find.text('A file on the server'));
    await type(tester, 'File path on the server', '/backups/shop.sql.gz');
    await tap(tester, button('Restore').last);
    await typeName(tester, 'shop-postgres');
    await tap(tester, button('Restore').last, rounds: 12);
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(seconds: 2));
      await settle(tester, rounds: 6);
    }
    expect(find.text('Restored'), findsOneWidget);
    expect(find.textContaining('Import finished', findRichText: true), findsOneWidget);
    await tap(tester, find.byTooltip('Close'));
    expect(button('Show last restore'), findsOneWidget);
  });

  appTest('restores a file from the phone', (tester) async {
    final mock = await startMock(tester);
    FilePickerPlatform.instance = _PhonePicker(_PhoneFile('shop.sql', 'SELECT 1;'));
    await open(tester, mock, Routes.database(_postgres, tab: 'backups'));
    await tap(tester, button('Restore a backup'));
    await tap(tester, find.text('A file on this phone'), rounds: 20);
    expect(find.text('shop.sql is on the server and ready.'), findsOneWidget);
    await tap(tester, button('Restore').last);
    await typeName(tester, 'shop-postgres');
    await tap(tester, button('Restore').last);
    expect(find.text('You can close this. The restore goes on.'), findsOneWidget);
    expect('${await call(tester, mock, '/audit-events')}', contains('api.database.import_started'));
  });

  for (final shape in shapes) {
    appTest('a schedule draws at ${shape.$1.width.toInt()} wide, text ${shape.$2}, ${shape.$3.name}', (tester) async {
      final mock = await startMock(tester);
      await open(tester, mock, DatabaseRoutes.backup(_postgres, _nightly), shape: shape);
      await tap(tester, editOf('Copies in storage'));
      await tap(tester, button('Cancel'));
      await scrollThrough(tester);
      await open(tester, mock, Routes.database(_postgres, tab: 'backups'), shape: shape);
      await tap(tester, button('Add'));
      await tap(tester, button('Cancel'));
      await tap(tester, button('Restore a backup'));
      await tap(tester, find.text('Backup storage'));
      expect(find.text('File path in the storage *'), findsOneWidget);
    });
  }
}
