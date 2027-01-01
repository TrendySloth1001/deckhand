import 'package:deckhand/features/shared_resource/data/volume_backups.dart';
import 'package:deckhand/features/shared_resource/resource_ref.dart';

import 'support.dart';

void main() {
  final volume = '/applications/$shop/storages/${id('volumestorefront')}';
  final key = StorageKey(ResourceRef(kind: ResourceKind.application, uuid: shop, name: ''), id('volumestorefront'));

  appTest('a saved S3 storage that is not usable now is not dropped in silence', (t) async {
    await t.open(volume);
    final storage = (await t.ask((api) => api.getList('/s3-storages'))).firstWhere((s) => s['is_usable'] == false);
    final name = '${storage['name']} (not usable)';
    await t.press('Replace');
    await t.toggle('Save to S3 storage');
    expect(find.text('Example backups'), findsOneWidget);
    expect(find.text(name), findsNothing, reason: 'only what is already saved');
    await t.press('Cancel');
    if (find.text('Discard').evaluate().isNotEmpty) await t.press('Discard');

    t.app.read(savedBackupSettingsProvider.notifier).keep(key, {
      'frequency': 'daily',
      'save_s3': true,
      's3_storage_uuids': [id('storagebackups'), storage['uuid']],
    });
    await settle(t.tester);
    await t.press('Edit');
    expect(find.text(name), findsOneWidget);
    await t.press('Save');
    expect(find.textContaining("won't save this schedule"), findsOneWidget);
    await t.toggle(name);
    await t.press('Save');
    expect(find.byType(SheetBody), findsNothing);
    expect(t.app.read(savedBackupSettingsProvider)[key]!['s3_storage_uuids'], [id('storagebackups')]);
  });

  appTest('a failed backup says why in the list', (t) async {
    await t.open(volume);
    await t.reveal(find.text('Failed'));
    expect(find.text('tar: write error: No space left on device'), findsOneWidget);
  });

  test('a run never has an empty line under its date', () {
    expect(VolumeBackupRun({'status': 'failed'}).summary, 'No file was made');
    expect(VolumeBackupRun({'status': 'failed', 'message': '\n first \nsecond'}).summary, 'first');
    expect(VolumeBackupRun({'status': 'running'}).summary, isNull);
  });
}
