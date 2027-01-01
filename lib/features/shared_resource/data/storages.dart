import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../resource_ref.dart';

enum StorageKind {
  volume('Volume', 'Volumes'),
  file('File', 'Files'),
  hostFile('Host file', 'Host files'),
  directory('Directory', 'Directories');

  const StorageKind(this.label, this.plural);
  final String label, plural;
}

class Storage {
  Storage(this.json, {required this.persistent});
  final Json json;

  /// A Docker volume, and not a file or directory on the server.
  final bool persistent;

  String get uuid => json.str('uuid') ?? '';
  String get mountPath => json.str('mount_path') ?? '';
  String get name => persistent ? json.str('name') ?? mountPath : mountPath;
  String? get source => persistent ? json.str('host_path') : json.str('fs_path');
  String? get content => json['content']?.toString();
  bool get contentHidden => !json.containsKey('content');
  bool get binary => json.boolean('is_binary') ?? false;
  bool get tooLarge => json.boolean('is_too_large') ?? false;
  bool get readOnly => json.boolean('is_readonly') ?? false;
  bool get previewSuffix => json.boolean('is_preview_suffix_enabled') ?? false;

  /// The part of a service that has it.
  String? get partUuid => json.str('resource_uuid');

  StorageKind get kind => persistent
      ? StorageKind.volume
      : json.boolean('is_directory') == true
      ? StorageKind.directory
      : json.boolean('is_host_file') == true
      ? StorageKind.hostFile
      : StorageKind.file;
  bool get canBackUp => kind == StorageKind.volume || kind == StorageKind.directory;
}

final storagesProvider = FutureProvider.autoDispose.family<List<Storage>, ResourceRef>((ref, r) async {
  final j = await ref.watch(apiProvider).getObject('${r.api}/storages');
  return [
    for (final s in j.objects('persistent_storages')) Storage(s, persistent: true),
    for (final s in j.objects('file_storages')) Storage(s, persistent: false),
  ];
});

/// The applications and databases inside a service, by uuid.
final servicePartNamesProvider = FutureProvider.autoDispose.family<Map<String, String>, String>((ref, uuid) async {
  final j = await ref.watch(apiProvider).getObject('/services/$uuid');
  return {
    for (final part in [...j.objects('applications'), ...j.objects('databases')])
      part.str('uuid') ?? '': part.str('human_name') ?? part.str('name') ?? 'Part',
  };
});

final storageRepositoryProvider = Provider<StorageRepository>((ref) => StorageRepository(ref.watch(apiProvider)));

class StorageRepository {
  const StorageRepository(this._api);
  final ApiClient _api;

  Future<void> create(ResourceRef r, Json body) => _api.post('${r.api}/storages', body: body);
  Future<void> update(ResourceRef r, Storage s, Json changes) =>
      _api.patch('${r.api}/storages', body: {...changes, 'uuid': s.uuid, 'type': s.persistent ? 'persistent' : 'file'});
  Future<void> delete(ResourceRef r, Storage s) => _api.delete('${r.api}/storages/${s.uuid}');
}
