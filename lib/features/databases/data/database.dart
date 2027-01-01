import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../../ui/status.dart';
import '../../shared_resource/shared_resource.dart';
import 'engine.dart';

class Database {
  Database(this.json)
    : engine = DbEngine.parse(json.str('database_type')),
      status = ResourceStatus.parse(json.str('status'));

  /// Every setting under the API's own name, so a section can show and edit it directly.
  final Json json;
  final DbEngine engine;
  final ResourceStatus status;

  String get uuid => json.str('uuid') ?? '';
  String get name => json.str('name') ?? engine.label;
  bool get stopped => !status.running && !status.changing;

  /// The credentials are only read on the first start. After that they live inside the database.
  bool get hasStarted => json.str('started_at') != null;

  /// A token without `read:sensitive` gets an answer without these fields.
  bool canRead(String field) => json.containsKey(field);

  bool get isPublic => json.boolean('is_public') ?? false;
  int? get publicPort => json.integer('public_port');

  Json? get server => json.object('destination')?.object('server');
  Json? get environment => json.object('environment');
  Json? get project => environment?.object('project');
  String get timezone => server?.object('settings')?.str('server_timezone') ?? 'server time';

  List<Json> get initScripts => json.objects('init_scripts');

  ResourceRef get ref => ResourceRef(
    kind: ResourceKind.database,
    uuid: uuid,
    name: name,
    serverUuid: server?.str('uuid'),
    projectUuid: project?.str('uuid'),
    environment: environment?.str('name'),
  );
}

class DatabaseRepository {
  const DatabaseRepository(this._api);
  final ApiClient _api;

  Future<Database> get(String uuid) async => Database(await _api.getObject('/databases/$uuid'));

  Future<void> update(String uuid, Map<String, Object?> changes) =>
      _api.patch('/databases/$uuid', body: databaseBody(changes));

  Future<void> start(String uuid) => _api.post('/databases/$uuid/start');
  Future<void> stop(String uuid) => _api.post('/databases/$uuid/stop');
  Future<void> restart(String uuid) => _api.post('/databases/$uuid/restart');
}

/// Configuration files travel as base64.
Map<String, Object?> databaseBody(Map<String, Object?> changes) => {
  for (final MapEntry(:key, :value) in changes.entries)
    key: key.endsWith('_conf') && value is String ? base64.encode(utf8.encode(value)) : value,
};

final databaseRepositoryProvider = Provider((ref) => DatabaseRepository(ref.watch(apiProvider)));

final databaseProvider = FutureProvider.autoDispose.family<Database, String>((ref, uuid) async {
  ref.refreshEvery(const Duration(seconds: 15));
  final database = await ref.watch(databaseRepositoryProvider).get(uuid);
  if (database.status.changing && ref.mounted) ref.refreshEvery(const Duration(seconds: 3));
  return database;
});
