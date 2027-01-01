import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import 'service.dart';

class ServicesRepository {
  ServicesRepository(this.api);
  final ApiClient api;
  final _busyUntil = <String, DateTime>{};

  /// Coolify only queues an action, so the status is read more often for a while after one.
  bool isSettling(String service) => _busyUntil[service]?.isAfter(DateTime.now()) ?? false;
  void _settle(String service) => _busyUntil[service] = DateTime.now().add(const Duration(seconds: 45));

  Future<Service> service(String uuid) async => Service(await api.getObject('/services/$uuid'));

  Future<ServicePart> part(PartKey key) async =>
      ServicePart(await api.getObject(key.api), service: key.service, database: key.database);

  Future<void> update(String uuid, Map<String, Object?> changes) async {
    final body = {...changes};
    final compose = body['docker_compose_raw'];
    if (compose is String) body['docker_compose_raw'] = base64.encode(utf8.encode(compose));
    await api.patch('/services/$uuid', body: body);
    if (body['instant_deploy'] == true) _settle(uuid);
  }

  /// [force] uses a domain even if something else has it.
  Future<void> updatePart(PartKey key, Map<String, Object?> changes, {bool force = false}) =>
      api.patch('${key.api}${force ? '?force_domain_override=1' : ''}', body: changes);

  Future<void> start(String uuid) => _act(uuid, '/services/$uuid/start');
  Future<void> restart(String uuid, {bool pull = false}) =>
      _act(uuid, '/services/$uuid/restart', {if (pull) 'latest': '1'});
  Future<void> stop(String uuid, {required bool cleanUp}) =>
      _act(uuid, '/services/$uuid/stop', {'docker_cleanup': cleanUp ? '1' : '0'});

  Future<void> startPart(PartKey key, {bool pull = false, bool rebuild = false}) =>
      _act(key.service, '${key.api}/start', {if (pull) 'latest': '1', if (rebuild) 'force': '1'});
  Future<void> restartPart(PartKey key) => _act(key.service, '${key.api}/restart');
  Future<void> stopPart(PartKey key) => _act(key.service, '${key.api}/stop');

  Future<void> _act(String service, String path, [Map<String, String>? query]) async {
    await api.post(path, query: query);
    _settle(service);
  }

  Future<ServicePlace> place(String uuid, int? environmentId, String? serverUuid) async {
    final home = await _home(environmentId);
    return ServicePlace(
      projectUuid: home?.$1.str('uuid'),
      project: home?.$1.str('name'),
      environment: home?.$2.str('name'),
      serverUuid: serverUuid ?? await _serverOf(uuid),
    );
  }

  Future<(Json, Json)?> _home(int? environmentId) async {
    if (environmentId == null) return null;
    for (final project in await api.getList('/projects')) {
      final environments = await api.getList('/projects/${project.str('uuid')}/environments');
      for (final e in environments) {
        if (e.integer('id') == environmentId) return (project, e);
      }
    }
    return null;
  }

  /// Only needed for a token without read:sensitive, which isn't told the server.
  Future<String?> _serverOf(String uuid) async {
    for (final server in await api.getList('/servers')) {
      final id = server.str('uuid');
      final resources = await api.getList('/servers/$id/resources');
      if (resources.any((r) => r.str('uuid') == uuid)) return id;
    }
    return null;
  }
}

final servicesProvider = Provider((ref) => ServicesRepository(ref.watch(apiProvider)));

/// Reads something, and again a while after the answer came, so a slow server isn't asked twice at once.
Future<T> _watch<T>(
  Ref ref,
  String service,
  Future<T> Function(ServicesRepository) read,
  bool Function(T) changing,
) async {
  final repo = ref.watch(servicesProvider);
  var quick = false;
  try {
    final value = await read(repo);
    quick = changing(value);
    return value;
  } finally {
    if (ref.mounted) ref.refreshEvery(Duration(seconds: quick || repo.isSettling(service) ? 3 : 15));
  }
}

final serviceProvider = FutureProvider.autoDispose.family<Service, String>(
  (ref, uuid) => _watch(ref, uuid, (repo) => repo.service(uuid), (s) => s.status.changing),
);

final servicePartProvider = FutureProvider.autoDispose.family<ServicePart, PartKey>(
  (ref, key) => _watch(ref, key.service, (repo) => repo.part(key), (p) => p.status.changing),
);

/// Its project, environment and server. Read once, because these hardly ever change.
final servicePlaceProvider = FutureProvider.autoDispose.family<ServicePlace, String>((ref, uuid) async {
  final repo = ref.watch(servicesProvider);
  final ids = await ref.watch(
    serviceProvider(uuid).selectAsync((s) => (environment: s.environmentId, server: s.server?.str('uuid'))),
  );
  return repo.place(uuid, ids.environment, ids.server);
});

/// Shows what an action or an edit changed.
void reloadService(WidgetRef ref, String uuid) {
  ref.invalidate(serviceProvider(uuid));
  ref.invalidate(servicePartProvider);
}
