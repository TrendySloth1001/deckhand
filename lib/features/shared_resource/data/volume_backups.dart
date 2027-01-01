import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../resource_ref.dart';
import 'refresh_while.dart';

@immutable
class StorageKey {
  const StorageKey(this.resource, this.uuid);
  final ResourceRef resource;
  final String uuid;

  String get api => '${resource.api}/storages/$uuid/backups';

  @override
  bool operator ==(Object other) => other is StorageKey && other.resource == resource && other.uuid == uuid;
  @override
  int get hashCode => Object.hash(resource, uuid);
}

/// How a run of a backup or a task went, in the words of the rest of the app.
ResourceStatus runStatus(String? raw) => switch (raw) {
  'success' => const ResourceStatus('Success', Tone.success),
  'failed' => const ResourceStatus('Failed', Tone.error),
  'running' => const ResourceStatus('Running', Tone.accent, changing: true),
  _ => ResourceStatus(raw ?? 'Unknown', Tone.neutral),
};

class VolumeBackupRun {
  VolumeBackupRun(Json j)
    : uuid = j.str('uuid') ?? '',
      status = runStatus(j.str('status')),
      size = j.integer('size'),
      filename = j.str('filename'),
      uploaded = j.boolean('s3_uploaded'),
      localDeleted = j.boolean('local_storage_deleted') ?? false,
      s3Deleted = j.boolean('s3_storage_deleted') ?? false,
      message = j.str('message'),
      startedAt = j.date('created_at'),
      finishedAt = j.date('finished_at');

  final String uuid;
  final ResourceStatus status;
  final int? size;
  final String? filename, message;
  final bool? uploaded;
  final bool localDeleted, s3Deleted;
  final DateTime? startedAt, finishedAt;

  /// What a list says under the date: how big it is and where, or why there is nothing. Null while it runs.
  String? get summary {
    if (size != null || filename != null) {
      return [if (size != null) bytes(size), if (filename != null) places].join(' · ');
    }
    if (status.tone != Tone.error) return null;
    final why = message?.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).firstOrNull;
    return why ?? 'No file was made';
  }

  String get places {
    final all = [
      if (filename != null && !localDeleted) 'On the server',
      if (uploaded == true && !s3Deleted) 'In S3 storage',
    ];
    return all.isEmpty ? 'None left' : all.join(', ');
  }
}

/// One page of runs. Null when the storage has no backup schedule.
class VolumeBackupRuns {
  VolumeBackupRuns(Json j)
    : runs = [for (final r in j.objects('executions')) VolumeBackupRun(r)],
      total = j.integer('total') ?? 0,
      messagesIncluded = j.boolean('message_included') ?? false;
  static const pageSize = 20;

  final List<VolumeBackupRun> runs;
  final int total;
  final bool messagesIncluded;
}

final volumeBackupRunsProvider = FutureProvider.autoDispose.family<VolumeBackupRuns?, (StorageKey, int)>((ref, key) {
  final (storage, page) = key;
  final api = ref.watch(apiProvider);
  return ref.refreshWhile(() async {
    try {
      return VolumeBackupRuns(
        await api.getObject('${storage.api}/executions', query: {'page': page, 'per_page': VolumeBackupRuns.pageSize}),
      );
    } on ApiException catch (e) {
      // The same 404 is also used for a storage that is gone.
      if (e.kind == ApiErrorKind.notFound && e.message.contains('schedule')) return null;
      rethrow;
    }
  }, changing: (found) => found?.runs.any((r) => r.status.changing) ?? false);
});

/// Coolify has no way to read a volume's backup settings. What was saved here is remembered
/// until the app closes, so it can at least be shown and edited again.
final savedBackupSettingsProvider = NotifierProvider<SavedBackupSettings, Map<StorageKey, Json>>(
  SavedBackupSettings.new,
);

class SavedBackupSettings extends Notifier<Map<StorageKey, Json>> {
  @override
  Map<StorageKey, Json> build() {
    ref.watch(apiProvider);
    return const {};
  }

  void keep(StorageKey key, Json settings) => state = {...state, key: settings};
  void forget(StorageKey key) => state = {...state}..remove(key);
}

/// [usable] is false while Coolify's own check of the storage fails. It then refuses to save it in a schedule.
typedef S3Option = ({String uuid, String name, bool usable});

final s3OptionsProvider = FutureProvider.autoDispose<List<S3Option>>(
  (ref) async => [
    for (final j in await ref.watch(apiProvider).getList('/s3-storages'))
      (uuid: j.str('uuid') ?? '', name: j.str('name') ?? 'S3 storage', usable: j.boolean('is_usable') ?? true),
  ],
);

final volumeBackupRepositoryProvider = Provider<VolumeBackupRepository>(VolumeBackupRepository.new);

class VolumeBackupRepository {
  const VolumeBackupRepository(this._ref);
  final Ref _ref;
  ApiClient get _api => _ref.read(apiProvider);

  /// Replaces the whole schedule: anything left out goes back to Coolify's default.
  Future<void> save(StorageKey key, Json settings) async {
    final j = await _api.put(key.api, body: settings);
    if (j is Map) _ref.read(savedBackupSettingsProvider.notifier).keep(key, Map<String, dynamic>.from(j));
  }

  Future<void> run(StorageKey key) => _api.post('${key.api}/run');
  Future<void> delete(StorageKey key) async {
    await _api.delete(key.api);
    _ref.read(savedBackupSettingsProvider.notifier).forget(key);
  }
}
