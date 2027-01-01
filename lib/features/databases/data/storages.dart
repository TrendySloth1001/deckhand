import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';

enum StorageType {
  s3('S3', 'https://s3.example.com', {'https', 'http'}),
  sftp('SFTP', 'sftp://backup.example.com:22/backups', {'sftp'}),
  ftps('FTPS', 'ftps://backup.example.com:21/backups', {'ftps'}),
  webdav('WebDAV', 'https://cloud.example.com/remote.php/dav/files/USER/backups', {'https', 'http'});

  const StorageType(this.label, this.example, this.schemes);
  final String label;
  final String example;
  final Set<String> schemes;
}

/// A place outside the server where backups are copied to.
class BackupStorage {
  BackupStorage(this.json) : type = StorageType.values.asNameMap()[json.str('type') ?? 's3'];
  final Json json;

  /// Null for a kind this app doesn't know yet.
  final StorageType? type;

  String get uuid => json.str('uuid') ?? '';
  String get name => json.str('name') ?? 'Storage';
  String get typeLabel => type?.label ?? json.str('type') ?? '';
  bool get usable => json.boolean('is_usable') ?? false;
}

/// A backup schedule that copies to a storage.
class StorageUse {
  const StorageUse(this.databaseUuid, this.databaseName, this.scheduleUuid, this.frequency);
  final String databaseUuid, databaseName, scheduleUuid, frequency;
}

class StorageRepository {
  const StorageRepository(this._api);
  final ApiClient _api;

  Future<List<BackupStorage>> list() async => [for (final j in await _api.getList('/s3-storages')) BackupStorage(j)];
  Future<BackupStorage> get(String uuid) async => BackupStorage(await _api.getObject('/s3-storages/$uuid'));

  Future<String> create(Map<String, Object?> values) async {
    final r = await _api.post('/s3-storages', body: values);
    return r is Map ? '${r['uuid']}' : '';
  }

  Future<void> update(String uuid, Map<String, Object?> changes) => _api.patch('/s3-storages/$uuid', body: changes);
  Future<void> delete(String uuid) => _api.delete('/s3-storages/$uuid');

  /// Coolify answers 200 either way, and says in the answer whether it could connect.
  Future<({bool valid, String message})> validate(String uuid) async {
    final r = await _api.post('/s3-storages/$uuid/validate');
    final j = r is Map ? Json.from(r) : <String, dynamic>{};
    final valid = j.boolean('valid') ?? false;
    return (valid: valid, message: j.str('message') ?? (valid ? 'The connection works.' : "Coolify couldn't connect."));
  }

  /// Keys that can log in to an SFTP server. Keys made for Git are refused there.
  Future<List<({String uuid, String name})>> loginKeys() async => [
    for (final k in await _api.getList('/security/keys'))
      if (k.boolean('is_git_related') != true) (uuid: k.str('uuid') ?? '', name: k.str('name') ?? 'Private key'),
  ];

  Future<List<StorageUse>> uses(String uuid) async => [
    for (final d in await _api.getList('/databases'))
      for (final b in d.objects('backup_configs'))
        if (b.boolean('save_s3') == true &&
            (b.str('s3_storage_uuid') == uuid || (b['s3_storage_uuids'] as List? ?? const []).contains(uuid)))
          StorageUse(d.str('uuid') ?? '', d.str('name') ?? 'Database', b.str('uuid') ?? '', b.str('frequency') ?? ''),
  ];
}

final storageRepositoryProvider = Provider((ref) => StorageRepository(ref.watch(apiProvider)));
final storagesProvider = FutureProvider.autoDispose((ref) => ref.watch(storageRepositoryProvider).list());
final storageProvider = FutureProvider.autoDispose.family<BackupStorage, String>(
  (ref, uuid) => ref.watch(storageRepositoryProvider).get(uuid),
);
final storageUsesProvider = FutureProvider.autoDispose.family<List<StorageUse>, String>(
  (ref, uuid) => ref.watch(storageRepositoryProvider).uses(uuid),
);
