import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/providers.dart';
import '../../../ui/status.dart';
import 'application.dart';

/// What Coolify said about a deployment it was asked for.
typedef Queued = ({String message, String? deployment});

class ApplicationRepository {
  const ApplicationRepository(this._api);
  final ApiClient _api;

  Future<AppInfo> load(String uuid) async => AppInfo(await _api.getObject('/applications/$uuid'));
  Future<void> update(String uuid, Json body) => _api.patch('/applications/$uuid', body: body);

  Future<Queued> deploy(String uuid, {bool force = false}) async =>
      _queued(await _api.post('/applications/$uuid/start', query: {if (force) 'force': 'true'}));
  Future<Queued> restart(String uuid) async => _queued(await _api.post('/applications/$uuid/restart'));
  Future<void> stop(String uuid, {required bool cleanUp}) =>
      _api.post('/applications/$uuid/stop', query: {'docker_cleanup': '$cleanUp'});
  Future<Queued> rollback(String uuid, String commit) async =>
      _queued(await _api.post('/applications/$uuid/rollback', body: {'commit': commit}));
  Future<void> cancelDeployment(String uuid) => _api.post('/deployments/$uuid/cancel');

  Future<void> addDestination(String uuid, String destination) =>
      _api.post('/applications/$uuid/destinations', body: {'destination_uuid': destination});
  Future<void> removeDestination(String uuid, String destination) =>
      _api.delete('/applications/$uuid/destinations/$destination');

  Future<Queued> savePreview(String uuid, Json body) async =>
      _queued(await _api.post('/applications/$uuid/previews', body: body));
  Future<void> updatePreview(String uuid, int pr, Json body) =>
      _api.patch('/applications/$uuid/previews/$pr', body: body);
  Future<void> deletePreview(String uuid, int pr) => _api.delete('/applications/$uuid/previews/$pr');

  static Queued _queued(Object? r) => r is Map
      ? (message: '${r['message'] ?? 'Queued'}', deployment: r['deployment_uuid']?.toString())
      : (message: 'Queued', deployment: null);
}

final applicationRepositoryProvider = Provider((ref) => ApplicationRepository(ref.watch(apiProvider)));

final applicationProvider = FutureProvider.autoDispose.family<AppInfo, String>((ref, uuid) async {
  ref.refreshEvery(const Duration(seconds: 15));
  final app = await ref.watch(applicationRepositoryProvider).load(uuid);
  if (ref.mounted && ResourceStatus.parse(app.status).changing) ref.refreshEvery(const Duration(seconds: 3));
  return app;
});

/// Where an application lives. Coolify only sends the environment's number with an application.
class AppPlace {
  const AppPlace({
    required this.projectUuid,
    required this.project,
    required this.environmentUuid,
    required this.environment,
  });
  final String projectUuid, project, environmentUuid, environment;
}

final appPlaceProvider = FutureProvider.autoDispose.family<AppPlace?, int>((ref, environmentId) async {
  final api = ref.watch(apiProvider);
  final projects = await api.getList('/projects');
  const atOnce = 4;
  for (var i = 0; i < projects.length; i += atOnce) {
    final some = await Future.wait([
      for (final p in projects.skip(i).take(atOnce)) api.getObject('/projects/${p['uuid']}'),
    ]);
    for (final p in some) {
      for (final e in p.objects('environments')) {
        if (e.integer('id') != environmentId) continue;
        return AppPlace(
          projectUuid: p.str('uuid') ?? '',
          project: p.str('name') ?? 'Project',
          environmentUuid: e.str('uuid') ?? '',
          environment: e.str('name') ?? 'Environment',
        );
      }
    }
  }
  return null;
});

/// A server and Docker network that an application runs on, or could run on.
class AppServer {
  const AppServer({
    required this.destinationUuid,
    required this.network,
    required this.serverUuid,
    required this.server,
    this.primary = false,
    this.swarm = false,
  });
  final String destinationUuid, network, serverUuid, server;
  final bool primary, swarm;
}

final appServersProvider = FutureProvider.autoDispose.family<List<AppServer>, String>((ref, uuid) async {
  final api = ref.watch(apiProvider);
  final [rows, servers] = await Future.wait([api.getList('/applications/$uuid/destinations'), api.getList('/servers')]);
  return [for (final r in rows) _server(r, servers.where((s) => s['uuid'] == r['server_uuid']).firstOrNull)];
});

/// Every network in the team, to add one of them.
final allDestinationsProvider = FutureProvider.autoDispose<List<AppServer>>((ref) async {
  final api = ref.watch(apiProvider);
  final [rows, servers] = await Future.wait([api.getList('/destinations'), api.getList('/servers')]);
  return [
    for (final r in rows)
      _server(r, servers.where((s) => s['uuid'] == (r['server_uuid'] ?? r.object('server')?['uuid'])).firstOrNull),
  ];
});

AppServer _server(Json row, Json? server) {
  final settings = server?.object('settings') ?? const {};
  return AppServer(
    destinationUuid: row.str('uuid') ?? '',
    network: row.str('network') ?? row.str('name') ?? '',
    serverUuid: server?.str('uuid') ?? row.str('server_uuid') ?? '',
    server: server?.str('name') ?? 'Server',
    primary: row.boolean('is_primary') ?? false,
    swarm: settings.boolean('is_swarm_manager') == true || settings.boolean('is_swarm_worker') == true,
  );
}

/// A GitHub or Gitea app that the repository can be cloned with.
class GitSource {
  const GitSource({required this.field, required this.uuid, required this.id, required this.model, required this.name});

  /// The name the API takes it by.
  final String field;
  final String uuid, model, name;
  final int? id;
}

final gitSourcesProvider = FutureProvider.autoDispose<List<GitSource>>((ref) async {
  final api = ref.watch(apiProvider);
  final [github, gitea] = await Future.wait([api.getList('/github-apps'), api.getList('/gitea-apps')]);
  GitSource one(Json r, String field, String model, String host) => GitSource(
    field: field,
    uuid: r.str('uuid') ?? '',
    id: r.integer('id'),
    model: model,
    name: '${r.str('name') ?? host} ($host)',
  );
  return [
    for (final r in github) one(r, 'github_app_uuid', 'GithubApp', 'GitHub'),
    for (final r in gitea)
      if (r.boolean('is_connected') != false) one(r, 'gitea_app_uuid', 'GiteaApp', 'Gitea'),
  ];
});

/// Applications whose saved settings the running container doesn't have yet.
/// Coolify's API doesn't say so, so this only knows about changes made in this app since it opened.
final redeployNeededProvider = NotifierProvider<RedeployNeeded, Set<String>>(RedeployNeeded.new);

class RedeployNeeded extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    // Starts empty for another Coolify.
    ref.watch(apiProvider);
    return const {};
  }

  void add(String uuid) => state = {...state, uuid};
  void clear(String uuid) => state = {...state}..remove(uuid);
}
