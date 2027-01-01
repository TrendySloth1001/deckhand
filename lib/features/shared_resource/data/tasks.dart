import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../../ui/ui.dart';
import '../resource_ref.dart';
import 'refresh_while.dart';
import 'volume_backups.dart' show runStatus;

@immutable
class TaskKey {
  const TaskKey(this.resource, this.uuid);
  final ResourceRef resource;
  final String uuid;
  String get api => '${resource.api}/scheduled-tasks/$uuid';

  @override
  bool operator ==(Object other) => other is TaskKey && other.resource == resource && other.uuid == uuid;
  @override
  int get hashCode => Object.hash(resource, uuid);
}

class ScheduledTask {
  ScheduledTask(this.json);
  final Json json;
  String get uuid => json.str('uuid') ?? '';
  String get name => json.str('name') ?? 'Task';
  String get frequency => json.str('frequency') ?? '';
  bool get enabled => json.boolean('enabled') ?? true;
  bool get commandHidden => !json.containsKey('command');

  /// Why Coolify turned it off by itself, for example after many failures.
  String? get disabledReason => json.str('disabled_reason');
  int get failures => json.integer('consecutive_failures') ?? 0;

  Map<String, Object?> get values => {
    for (final k in ['name', 'command', 'frequency', 'container', 'timeout']) k: json[k],
    'use_shell': json.boolean('use_shell') ?? true,
  };
}

class TaskRun {
  TaskRun(Json j)
    : status = runStatus(j.str('status')),
      message = j.str('message'),
      messageHidden = !j.containsKey('message'),
      retries = j.integer('retry_count') ?? 0,
      took = switch (j.decimal('duration')) {
        final d? => Duration(milliseconds: (d * 1000).round()),
        null => null,
      },
      startedAt = j.date('started_at') ?? j.date('created_at');

  final ResourceStatus status;
  final String? message;
  final bool messageHidden;
  final int retries;
  final Duration? took;
  final DateTime? startedAt;
}

final tasksProvider = FutureProvider.autoDispose.family<List<ScheduledTask>, ResourceRef>(
  (ref, r) async => [
    for (final j in await ref.watch(apiProvider).getList('${r.api}/scheduled-tasks')) ScheduledTask(j),
  ],
);

final taskRunsProvider = FutureProvider.autoDispose.family<List<TaskRun>, TaskKey>((ref, key) {
  final api = ref.watch(apiProvider);
  return ref.refreshWhile(() async {
    final runs = [for (final j in await api.getList('${key.api}/executions')) TaskRun(j)];
    return runs..sort((a, b) => (b.startedAt ?? DateTime(0)).compareTo(a.startedAt ?? DateTime(0)));
  }, changing: (runs) => runs.any((r) => r.status.changing));
});

final taskRepositoryProvider = Provider<TaskRepository>((ref) => TaskRepository(ref.watch(apiProvider)));

class TaskRepository {
  const TaskRepository(this._api);
  final ApiClient _api;

  Future<void> create(ResourceRef r, Json values) => _api.post('${r.api}/scheduled-tasks', body: values);
  Future<void> update(TaskKey key, Json changes) => _api.patch(key.api, body: changes);
  Future<void> delete(TaskKey key) => _api.delete(key.api);
  Future<void> run(TaskKey key) => _api.post('${key.api}/execute');
}
