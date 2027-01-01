import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import 'server.dart';

/// The parts of a server that have their own address in the API.
enum ServerPart {
  cleanup('docker-cleanup'),
  drains('log-drains'),
  sentinel('sentinel'),
  scanning('image-scanning'),
  tunnel('cloudflare-tunnel'),
  proxy('proxy'),
  registries('registries'),
  transfer('transfer');

  const ServerPart(this.path);
  final String path;
}

typedef PartKey = (String uuid, ServerPart part);

class ServersRepository {
  const ServersRepository(this._api);
  final ApiClient _api;

  Future<List<Server>> list() async => [for (final j in await _api.getList('/servers')) Server.fromJson(j)];
  Future<Server> get(String uuid) async => Server.fromJson(await _api.getObject('/servers/$uuid'));
  Future<String> create(Json body) async => (await _api.post('/servers', body: body) as Map)['uuid'] as String;
  Future<void> update(String uuid, Json changes) => _api.patch('/servers/$uuid', body: changes);

  /// [install] also installs Docker and starts the proxy.
  Future<void> validate(String uuid, {required bool install}) =>
      _api.post('/servers/$uuid/validate', body: {'install': install});

  /// Without a [key], the key that the server sends next is trusted.
  Future<void> resetHostKey(String uuid, {String? key}) =>
      _api.post('/servers/$uuid/host-key/reset', body: {'ssh_host_key': key});

  /// [removeData] erases the containers, volumes and files of the resources on the server itself.
  Future<void> delete(
    String uuid, {
    required bool withResources,
    required bool removeData,
    required bool fromProvider,
    required bool removeSshKey,
  }) => _api.delete(
    '/servers/$uuid',
    query: {
      'force': withResources,
      'remove_resources_from_server': removeData,
      'delete_from_provider': fromProvider,
      'remove_ssh_key': removeSshKey,
    },
  );

  Future<Json> part(PartKey key) => _api.getObject('/servers/${key.$1}/${key.$2.path}');
  Future<void> updatePart(PartKey key, Json changes) => _api.patch('/servers/${key.$1}/${key.$2.path}', body: changes);

  Future<void> restartProxy(String uuid) => _api.post('/servers/$uuid/proxy/restart');
  Future<void> saveProxyConfiguration(String uuid, String text) =>
      _api.put('/servers/$uuid/proxy/configuration', body: {'configuration': base64Encode(utf8.encode(text))});

  Future<void> runCleanup(String uuid, {required bool volumes, required bool networks}) => _api.post(
    '/servers/$uuid/docker-cleanup/run',
    body: {'delete_unused_volumes': volumes, 'delete_unused_networks': networks},
  );

  /// Returns what Coolify says about the server's address afterwards.
  Future<String?> setTunnel(String uuid, {required bool on}) async =>
      _message(await _api.post('/servers/$uuid/cloudflare-tunnel/${on ? 'enable' : 'disable'}'));

  Future<void> logIn(String uuid, Json login) => _api.post('/servers/$uuid/registries', body: login);
  Future<String?> checkLogin(String uuid, String registry) async =>
      _message(await _api.post('/servers/$uuid/registries/${Uri.encodeComponent(registry)}/check'));
  Future<void> logOut(String uuid, String registry) =>
      _api.delete('/servers/$uuid/registries/${Uri.encodeComponent(registry)}');

  Future<void> migrate(String uuid, Json target) => _api.post('/servers/$uuid/migrate', body: target);

  /// Says that another Coolify has the server now, when the transfer ended without an answer.
  Future<void> markTransferred(String uuid, {String? to}) =>
      _api.post('/servers/$uuid/transfer/complete', body: {'target_instance_url': ?to});

  String? _message(Object? answer) => answer is Map ? answer['message'] as String? : null;
}

final serversRepositoryProvider = Provider.autoDispose((ref) => ServersRepository(ref.watch(apiProvider)));

/// Until when a server is checked every few seconds, because Coolify is validating it and doesn't say when it is done.
final watchCloselyProvider = NotifierProvider.autoDispose.family<WatchClosely, DateTime?, String>(WatchClosely.new);

class WatchClosely extends Notifier<DateTime?> {
  WatchClosely(this.uuid);
  final String uuid;

  @override
  DateTime? build() => null;

  void start() => state = DateTime.now().add(const Duration(seconds: 45));
}

final serversProvider = FutureProvider.autoDispose((ref) {
  ref.refreshEvery(const Duration(seconds: 15));
  return ref.watch(serversRepositoryProvider).list();
});

final serverProvider = FutureProvider.autoDispose.family<Server, String>((ref, uuid) {
  final until = ref.watch(watchCloselyProvider(uuid));
  ref.refreshEvery(Duration(seconds: until != null && DateTime.now().isBefore(until) ? 3 : 15));
  return ref.watch(serversRepositoryProvider).get(uuid);
});

final serverPartProvider = FutureProvider.autoDispose.family<Json, PartKey>((ref, key) {
  final every = switch (key.$2) {
    ServerPart.proxy || ServerPart.transfer => 5,
    ServerPart.scanning || ServerPart.sentinel => 15,
    _ => null,
  };
  if (every != null) ref.refreshEvery(Duration(seconds: every));
  return ref.watch(serversRepositoryProvider).part(key);
});

/// Whether another Coolify manages the server, from its [ServerPart.transfer]. Only an archive is left here then.
bool isTransferredAway(Json? part) => part?.object('transfer')?.str('status') == 'transferred';

final serverResourcesProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, uuid) {
  ref.refreshEvery(const Duration(seconds: 15));
  return ref.watch(apiProvider).getList('/servers/$uuid/resources');
});

/// Domains grouped by the address they should point to.
final serverDomainsProvider = FutureProvider.autoDispose.family<List<Json>, String>(
  (ref, uuid) => ref.watch(apiProvider).getList('/servers/$uuid/domains'),
);

final cleanupRunsProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, uuid) {
  ref.refreshEvery(const Duration(seconds: 5));
  return ref.watch(apiProvider).getList('/servers/$uuid/docker-cleanup/executions');
});

/// Resources on one server with a security problem that an update fixes.
final serverProblemsProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, uuid) async {
  final all = await ref
      .watch(apiProvider)
      .getObject('/vulnerabilities', query: {'status': 'update_now,update_available'});
  return [
    for (final r in all.objects('resources'))
      if (r.str('server_uuid') == uuid) r,
  ];
});
