import 'dart:convert';

import 'package:deckhand/features/databases/data/backups.dart';
import 'package:deckhand/features/databases/data/database.dart';
import 'package:deckhand/features/databases/data/engine.dart';
import 'package:deckhand/features/databases/data/schedule_time.dart';
import 'package:deckhand/features/databases/widgets/backup_fields.dart';
import 'package:deckhand/features/databases/widgets/database_fields.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('schedules are put in words, and unusual ones are left alone', () {
    for (final (cron, words) in [
      ('every_minute', 'Every minute'),
      ('@daily', 'Every day at 00:00'),
      ('*/15 * * * *', 'Every 15 minutes'),
      ('5 * * * *', 'Every hour, 5 min past'),
      ('0 */6 * * *', 'Every 6 hours'),
      ('0 2 * * *', 'Every day at 02:00'),
      ('30 3 * * 1', 'Every Monday at 03:30'),
      ('0 9 * * 1-5', 'Monday to Friday at 09:00'),
      ('weekly', 'Every Sunday at 00:00'),
      ('monthly', 'Day 1 of every month at 00:00'),
      ('yearly', 'Every 1 January at 00:00'),
      ('0 2 1-7 * 1', '0 2 1-7 * 1'),
      ('1,31 * * * *', '1,31 * * * *'),
      ('nonsense', 'nonsense'),
    ]) {
      expect(describeSchedule(cron), words, reason: cron);
    }
  });

  test('only a changed time is sent', () {
    expect(withFrequency({'timeout': 60}, current: '30 3 * * 1'), {'timeout': 60});
    expect(withFrequency({'every': 'daily'}, current: '30 3 * * 1'), {'frequency': 'daily'});
    expect(withFrequency({'frequency': '1 1 * * *'}, current: '30 3 * * 1'), {'frequency': '1 1 * * *'});
    expect(timeValues('0 0 * * *')['every'], 'daily');
  });

  test('configuration files are sent as base64, other fields as they are', () {
    final body = databaseBody({'postgres_conf': 'a = é', 'name': 'x', 'health_check_interval': 30});
    expect(utf8.decode(base64.decode(body['postgres_conf']! as String)), 'a = é');
    expect((body['name'], body['health_check_interval']), ('x', 30));
  });

  test('every kind has its own credentials', () {
    for (final engine in DbEngine.values) {
      final fields = credentialFields(Database({'database_type': 'standalone-${engine.name}'}));
      expect(fields.isEmpty, engine == DbEngine.sqlite || engine == DbEngine.unknown, reason: engine.name);
    }
    expect(DbEngine.parse('standalone-keydb'), DbEngine.keydb);
    expect(DbEngine.parse('something-new'), DbEngine.unknown);
  });

  test('a backup whose upload failed is not called a success', () {
    expect(const BackupRun({'status': 'success', 's3_uploaded': false}).status.label, 'Upload failed');
    expect(const BackupRun({'status': 'success', 's3_uploaded': null}).status.label, 'Success');
    expect(const BackupRun({'status': 'success', 'local_storage_deleted': true}).places, 'No copy left');
  });
}
