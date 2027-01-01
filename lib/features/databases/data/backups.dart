import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../../ui/status.dart';
import '../../shared_resource/shared_resource.dart';

/// When a database is backed up, and where the copies go.
class BackupSchedule {
  BackupSchedule(this.json) : runs = [for (final r in json.objects('executions')) BackupRun(r)] {
    runs.sort((a, b) => (b.startedAt ?? DateTime(0)).compareTo(a.startedAt ?? DateTime(0)));
  }

  final Json json;

  /// Newest first.
  final List<BackupRun> runs;

  String get uuid => json.str('uuid') ?? '';
  String get frequency => json.str('frequency') ?? '';
  String get when => describeSchedule(frequency);
  bool get enabled => json.boolean('enabled') ?? true;
  bool get toStorage => json.boolean('save_s3') ?? false;
  bool get keepsLocal => !(json.boolean('disable_local_backup') ?? false);
  bool get dumpsAll => json.boolean('dump_all') ?? false;
  String? get databases => json.str('databases_to_backup');

  List<String> get storageUuids {
    final list = json['s3_storage_uuids'];
    if (list is List && list.isNotEmpty) return [for (final u in list) '$u'];
    return [?json.str('s3_storage_uuid')];
  }
}

class BackupRun {
  const BackupRun(this.json);
  final Json json;

  String get uuid => json.str('uuid') ?? '';
  String? get filename => json.str('filename');
  String? get databaseName => json.str('database_name');

  /// Missing for a token without `read:sensitive`.
  String? get message => json.str('message');
  int? get size => json.integer('size');
  DateTime? get startedAt => json.date('created_at');
  bool get running => json.str('status') == 'running';
  bool get succeeded => json.str('status') == 'success';
  bool get localDeleted => json.boolean('local_storage_deleted') ?? false;
  bool get inStorage => json.boolean('s3_uploaded') == true && json.boolean('s3_storage_deleted') != true;

  Duration? get took {
    final end = json.date('finished_at'), start = startedAt;
    return running || end == null || start == null ? null : end.difference(start);
  }

  ResourceStatus get status => switch (json.str('status')) {
    'running' => const ResourceStatus('In progress', Tone.warning, changing: true),
    'failed' => const ResourceStatus('Failed', Tone.error),
    // The dump is safe on the server, but the copy never arrived.
    'success' when json.boolean('s3_uploaded') == false => const ResourceStatus('Upload failed', Tone.warning),
    'success' => const ResourceStatus('Success', Tone.success),
    final other => ResourceStatus(other ?? 'Unknown', Tone.neutral),
  };

  /// Where copies of this backup are now.
  String get places {
    if (running) return 'Being made';
    final places = [if (filename != null && !localDeleted) 'Server', if (inStorage) 'S3 storage'];
    return places.isEmpty ? 'No copy left' : places.join(' and ');
  }
}

class BackupRepository {
  const BackupRepository(this._api);
  final ApiClient _api;

  static String _path(String database) => '/databases/$database/backups';

  Future<List<BackupSchedule>> list(String database) async => [
    for (final j in await _api.getList(_path(database))) BackupSchedule(j),
  ];

  Future<void> create(String database, Map<String, Object?> values) => _api.post(_path(database), body: values);

  Future<void> update(String database, String schedule, Map<String, Object?> changes) =>
      _api.patch('${_path(database)}/$schedule', body: changes);

  Future<void> runNow(String database, String schedule) => update(database, schedule, {'backup_now': true});

  Future<void> delete(String database, String schedule, {required bool fromStorage}) =>
      _api.delete('${_path(database)}/$schedule', query: {'delete_s3': fromStorage});

  Future<void> deleteRun(String database, String schedule, String run, {required bool fromStorage}) =>
      _api.delete('${_path(database)}/$schedule/executions/$run', query: {'delete_s3': fromStorage});
}

final backupRepositoryProvider = Provider((ref) => BackupRepository(ref.watch(apiProvider)));

final backupsProvider = FutureProvider.autoDispose.family<List<BackupSchedule>, String>((ref, database) async {
  ref.refreshEvery(const Duration(seconds: 15));
  final list = await ref.watch(backupRepositoryProvider).list(database);
  if (ref.mounted && list.any((s) => s.runs.any((r) => r.running))) ref.refreshEvery(const Duration(seconds: 3));
  return list;
});
