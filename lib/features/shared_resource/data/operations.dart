import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../resource_ref.dart';

typedef Destination = ({String uuid, String name, String server, String? serverUuid});

/// Every Docker network the team can put resources on.
final destinationsProvider = FutureProvider.autoDispose<List<Destination>>((ref) async {
  final api = ref.watch(apiProvider);
  final (destinations, servers) = await (api.getList('/destinations'), api.getList('/servers')).wait;
  final names = {for (final s in servers) s.str('uuid'): s.str('name')};
  return [
    for (final d in destinations)
      (
        uuid: d.str('uuid') ?? '',
        name: d.str('name') ?? d.str('network') ?? 'Network',
        server: names[d.str('server_uuid')] ?? 'Unknown server',
        serverUuid: d.str('server_uuid'),
      ),
  ];
});

typedef EnvironmentPlace = ({String uuid, String name, String project, String projectUuid});

final environmentsProvider = FutureProvider.autoDispose<List<EnvironmentPlace>>((ref) async {
  final api = ref.watch(apiProvider);
  final projects = await api.getList('/projects');
  final lists = await Future.wait([for (final p in projects) api.getList('/projects/${p.str('uuid')}/environments')]);
  return [
    for (final (i, p) in projects.indexed)
      for (final e in lists[i])
        (
          uuid: e.str('uuid') ?? '',
          name: e.str('name') ?? '',
          project: p.str('name') ?? 'Project',
          projectUuid: p.str('uuid') ?? '',
        ),
  ];
});

final operationsProvider = Provider<OperationsRepository>((ref) => OperationsRepository(ref.watch(apiProvider)));

class OperationsRepository {
  const OperationsRepository(this._api);
  final ApiClient _api;

  Future<void> move(ResourceRef r, String environmentUuid) =>
      _api.post('${r.api}/move', body: {'environment_uuid': environmentUuid});

  /// Returns the uuid of the copy.
  Future<String?> clone(ResourceRef r, Json body) async {
    final j = await _api.post('${r.api}/clone', body: body);
    return j is Map<String, dynamic> ? j.str('uuid') : null;
  }

  Future<void> migrate(ResourceRef r, Json body) => _api.post('${r.api}/migrate', body: body);

  Future<void> delete(ResourceRef r, Map<String, bool> choices) =>
      _api.delete(r.api, query: {for (final c in choices.entries) c.key: '${c.value}'});
}
