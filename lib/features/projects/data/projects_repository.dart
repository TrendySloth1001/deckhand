import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../shared_resource/shared_resource.dart';
import 'projects.dart';

class ProjectsRepository {
  const ProjectsRepository(this._api);
  final ApiClient _api;

  Future<List<Project>> list() async => [for (final j in await _api.getList('/projects')) Project.fromJson(j)];

  Future<Project> get(String uuid) async => Project.fromJson(await _api.getObject('/projects/$uuid'));

  Future<List<ProjectEnvironment>> environments(String uuid) async => [
    for (final j in await _api.getList('/projects/$uuid/environments')) ProjectEnvironment.fromJson(j),
  ];

  /// Every resource of the team, in one request.
  Future<List<ResourceItem>> resources() async => [
    for (final j in await _api.getList('/resources')) ResourceItem.fromJson(j, j.str('type') ?? 'application'),
  ];

  Future<EnvironmentDetails> environment(String project, String nameOrUuid) async {
    final [answer, databases] = await Future.wait<Object>([
      _api.getObject('/projects/$project/${Uri.encodeComponent(nameOrUuid)}'),
      _api.getList('/databases'),
    ]);
    final j = answer as Json;
    final environment = ProjectEnvironment.fromJson(j);
    const inDetails = {
      'applications': 'application',
      'postgresqls': 'standalone-postgresql',
      'mysqls': 'standalone-mysql',
      'mariadbs': 'standalone-mariadb',
      'mongodbs': 'standalone-mongodb',
      'redis': 'standalone-redis',
      'services': 'service',
    };
    final found = [
      for (final MapEntry(:key, value: type) in inDetails.entries)
        for (final r in j.objects(key)) ResourceItem.fromJson(r, type),
    ];
    final known = {for (final r in found) r.uuid};
    return EnvironmentDetails(environment, [
      ...found,
      // KeyDB, Dragonfly, ClickHouse and SQLite are missing from the environment's own answer.
      for (final d in databases as List<Json>)
        if (environment.id != null && d.integer('environment_id') == environment.id && !known.contains(d.str('uuid')))
          ResourceItem.fromJson(d, d.str('database_type') ?? d.str('type') ?? 'database'),
    ]);
  }

  Future<String> create(Map<String, Object?> values) async =>
      createdUuid(await _api.post('/projects', body: withoutNulls(values)));
  Future<void> update(String uuid, Map<String, Object?> values) => _api.patch('/projects/$uuid', body: values);
  Future<void> delete(String uuid) => _api.delete('/projects/$uuid');

  /// The API takes only a name here. A description is added later, by editing.
  Future<String> createEnvironment(String project, String name) async =>
      createdUuid(await _api.post('/projects/$project/environments', body: {'name': name}));
  Future<void> updateEnvironment(String project, String uuid, Map<String, Object?> values) =>
      _api.patch('/projects/$project/environments/$uuid', body: values);
  Future<void> deleteEnvironment(String project, String uuid) => _api.delete('/projects/$project/environments/$uuid');

  /// Coolify's own words when it did nothing, for example because a deployment is already queued.
  Future<String?> run(ResourceItem resource, ResourceAction action) async {
    final answer = await _api.post('/${resource.kind.path}/${resource.uuid}/${action.name}');
    final skipped =
        resource.kind == ResourceKind.application &&
        action != ResourceAction.stop &&
        answer is Map &&
        answer['deployment_uuid'] == null;
    return skipped ? answer['message'] as String? : null;
  }
}

/// The names are the last part of the API address.
enum ResourceAction { start, restart, stop }

/// The uuid in the answer to a create request.
String createdUuid(Object? answer) {
  final uuid = answer is Map ? answer['uuid'] : null;
  if (uuid is String && uuid.isNotEmpty) return uuid;
  throw const ApiException(ApiErrorKind.other, 'Coolify sent an answer this app does not understand.');
}

/// Most create routes refuse an explicit null for a field that was left empty.
Map<String, Object?> withoutNulls(Map<String, Object?> values) => {
  for (final e in values.entries)
    if (e.value != null) e.key: e.value,
};

final projectsRepositoryProvider = Provider((ref) => ProjectsRepository(ref.watch(apiProvider)));

final projectsProvider = FutureProvider.autoDispose((ref) => ref.watch(projectsRepositoryProvider).list());

final projectProvider = FutureProvider.autoDispose.family<Project, String>(
  (ref, uuid) => ref.watch(projectsRepositoryProvider).get(uuid),
);

/// The ids of each project's environments. A project that fails to load is left out, so its card shows no counts.
///
/// The list of projects has no environments, so this asks once per project. That is why it doesn't refresh by itself.
final projectEnvironmentsProvider = FutureProvider.autoDispose<Map<String, List<ProjectEnvironment>>>((ref) async {
  final repository = ref.watch(projectsRepositoryProvider);
  final projects = await ref.watch(projectsProvider.future);
  final found = <String, List<ProjectEnvironment>>{};
  const atOnce = 6;
  for (var i = 0; i < projects.length; i += atOnce) {
    await Future.wait([
      for (final p in projects.skip(i).take(atOnce))
        repository.environments(p.uuid).then<void>((e) => found[p.uuid] = e, onError: (_) {}),
    ]);
  }
  return found;
});

final allResourcesProvider = FutureProvider.autoDispose((ref) {
  ref.refreshEvery(const Duration(seconds: 15));
  return ref.watch(projectsRepositoryProvider).resources();
});

typedef EnvironmentKey = ({String project, String environment});

final environmentProvider = FutureProvider.autoDispose.family<EnvironmentDetails, EnvironmentKey>((ref, key) {
  ref.refreshEvery(const Duration(seconds: 15));
  return ref.watch(projectsRepositoryProvider).environment(key.project, key.environment);
});
