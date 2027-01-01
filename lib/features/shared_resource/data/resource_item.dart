import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../../ui/ui.dart';
import '../resource_ref.dart';

/// Every resource of the team, as Coolify sends it. The answer is large, so all lists share this one request.
final resourcesJsonProvider = FutureProvider.autoDispose<List<Json>>((ref) {
  ref.refreshEvery(const Duration(seconds: 15));
  return ref.watch(apiProvider).getList('/resources');
});

final resourceItemsProvider = FutureProvider.autoDispose<List<ResourceItem>>(
  (ref) async => [
    for (final j in await ref.watch(resourcesJsonProvider.future))
      ResourceItem.fromJson(j, j.str('type') ?? 'application'),
  ],
);

/// The names are the last part of the API address.
enum ResourceAction { start, restart, stop }

/// Coolify's own words when it did nothing, for example because a deployment is already queued.
final resourceActionProvider = Provider((ref) {
  final api = ref.watch(apiProvider);
  return (ResourceItem resource, ResourceAction action) async {
    final answer = await api.post('/${resource.kind.path}/${resource.uuid}/${action.name}');
    final skipped =
        resource.kind == ResourceKind.application &&
        action != ResourceAction.stop &&
        answer is Map &&
        answer['deployment_uuid'] == null;
    return skipped ? answer['message'] as String? : null;
  };
});

/// An application, database or service, with what a list needs.
@immutable
class ResourceItem {
  const ResourceItem({
    required this.kind,
    required this.uuid,
    required this.name,
    required this.type,
    required this.status,
    this.environmentId,
    this.description,
    this.domain,
    this.server,
  });

  /// [type] is Coolify's own word, for example `application`, `service` or `standalone-redis`.
  factory ResourceItem.fromJson(Json j, String type) {
    final kind = switch (type) {
      'application' => ResourceKind.application,
      'service' => ResourceKind.service,
      _ => ResourceKind.database,
    };
    return ResourceItem(
      kind: kind,
      uuid: j.str('uuid') ?? '',
      name: j.str('name') ?? 'Resource',
      type: switch (kind) {
        ResourceKind.application => buildPackName(j.str('build_pack')),
        ResourceKind.service => j.str('service_type') ?? 'Docker Compose',
        ResourceKind.database => databaseName(type),
      },
      status: ResourceStatus.parse(j.str('status')),
      environmentId: j.integer('environment_id'),
      description: j.str('description'),
      domain: j.str('fqdn')?.split(',').first.trim().replaceFirst(RegExp('^https?://'), ''),
      server: j.object('destination')?.object('server')?.str('name'),
    );
  }

  final ResourceKind kind;
  final String uuid;
  final String name;

  /// What it is, in words: `Railpack`, `PostgreSQL`, `plausible`.
  final String type;
  final ResourceStatus status;
  final int? environmentId;
  final String? description;
  final String? domain;

  /// Only known when the token may read secrets.
  final String? server;

  bool get healthy => status.running && status.tone == Tone.success;

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    return q.isEmpty ||
        [name, type, status.label, description, domain, server].any((v) => v != null && v.toLowerCase().contains(q));
  }
}

/// How many resources run, for a project or an environment.
ResourceStatus? runningSummary(Iterable<ResourceItem> resources) {
  if (resources.isEmpty) return null;
  final ok = resources.where((r) => r.healthy).length;
  return ok == resources.length
      ? const ResourceStatus('All running', Tone.success, running: true)
      : ResourceStatus('$ok of ${resources.length} healthy', ok == 0 ? Tone.error : Tone.warning);
}

String buildPackName(String? pack) => switch (pack) {
  'railpack' => 'Railpack',
  'nixpacks' => 'Nixpacks',
  'static' => 'Static',
  'dockerfile' => 'Dockerfile',
  'dockercompose' => 'Docker Compose',
  'dockerimage' => 'Docker Image',
  _ => pack ?? 'Application',
};

String databaseName(String type) => switch (type.replaceFirst('standalone-', '')) {
  'postgresql' => 'PostgreSQL',
  'mysql' => 'MySQL',
  'mariadb' => 'MariaDB',
  'mongodb' => 'MongoDB',
  'redis' => 'Redis',
  'keydb' => 'KeyDB',
  'dragonfly' => 'Dragonfly',
  'clickhouse' => 'ClickHouse',
  'sqlite' => 'SQLite',
  final other => other,
};
