import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../../core/router.dart';
import '../../../ui/status.dart';
import '../../shared_resource/shared_resource.dart';

@immutable
class ServerSummary {
  const ServerSummary({
    required this.uuid,
    required this.name,
    this.description,
    this.ip,
    required this.status,
    required this.ok,
  });

  factory ServerSummary.fromJson(Json j) {
    final settings = j.object('settings') ?? const {};
    final reachable = j.boolean('is_reachable') ?? settings.boolean('is_reachable');
    final usable = j.boolean('is_usable') ?? settings.boolean('is_usable');
    // The same words as the dashboard on the website.
    final (label, tone) = switch ((reachable, usable)) {
      _ when settings.boolean('force_disabled') == true => ('Disabled', Tone.error),
      (false, false) => ('Unavailable', Tone.error),
      (false, _) => ('Unreachable', Tone.error),
      (_, false) => ('Not ready', Tone.warning),
      (null, null) => ('Unknown', Tone.neutral),
      _ => ('Ready', Tone.success),
    };
    return ServerSummary(
      uuid: j.str('uuid') ?? '',
      name: j.str('name') ?? 'Server',
      description: j.str('description'),
      ip: j.str('ip'),
      status: ResourceStatus(label, tone),
      ok: tone == Tone.success || tone == Tone.neutral,
    );
  }

  final String uuid, name;
  final String? description, ip;
  final ResourceStatus status;
  final bool ok;
}

@immutable
class ResourceSummary {
  const ResourceSummary({
    required this.uuid,
    required this.name,
    required this.kind,
    required this.typeLabel,
    this.description,
    this.domains,
    this.repository,
    this.rawStatus,
    this.serverOk = true,
    this.crashed = false,
    this.updatedAt,
  });

  factory ResourceSummary.fromJson(Json j) {
    final type = j.str('type') ?? '';
    final kind = switch (type) {
      'application' => ResourceKind.application,
      'service' => ResourceKind.service,
      _ => ResourceKind.database,
    };
    return ResourceSummary(
      uuid: j.str('uuid') ?? '',
      name: j.str('name') ?? 'Resource',
      kind: kind,
      typeLabel: _typeLabel(type),
      description: j.str('description'),
      domains: j.str('fqdn'),
      repository: j.str('git_repository') ?? j.str('docker_registry_image_name'),
      rawStatus: j.str('status'),
      serverOk: j.boolean('server_status') ?? true,
      crashed: j.str('last_restart_type') == 'crash' && (j.integer('restart_count') ?? 0) > 0,
      updatedAt: j.date('updated_at'),
    );
  }

  final String uuid, name, typeLabel;
  final ResourceKind kind;
  final String? description, domains, repository, rawStatus;
  final bool serverOk, crashed;
  final DateTime? updatedAt;

  ResourceStatus get status => ResourceStatus.parse(rawStatus);
  String get route => resourceRoute(kind, uuid);

  static String _typeLabel(String type) => switch (type.replaceFirst('standalone-', '')) {
    'application' => 'Application',
    'service' => 'Service',
    'postgresql' => 'PostgreSQL',
    'mysql' => 'MySQL',
    'mariadb' => 'MariaDB',
    'mongodb' => 'MongoDB',
    'redis' => 'Redis',
    'keydb' => 'KeyDB',
    'dragonfly' => 'Dragonfly',
    'clickhouse' => 'ClickHouse',
    'sqlite' => 'SQLite',
    _ => 'Database',
  };
}

String resourceRoute(ResourceKind kind, String uuid) => switch (kind) {
  ResourceKind.application => Routes.application(uuid),
  ResourceKind.database => Routes.database(uuid),
  ResourceKind.service => Routes.service(uuid),
};

@immutable
class ProjectSummary {
  const ProjectSummary(this.uuid, this.name, this.description);
  factory ProjectSummary.fromJson(Json j) =>
      ProjectSummary(j.str('uuid') ?? '', j.str('name') ?? 'Project', j.str('description'));
  final String uuid, name;
  final String? description;
}

final homeServersProvider = FutureProvider.autoDispose<List<ServerSummary>>((ref) async {
  ref.refreshEvery(const Duration(seconds: 15));
  return [for (final j in await ref.watch(apiProvider).getList('/servers')) ServerSummary.fromJson(j)];
});

/// Every application, service and database. The answer is large, so it is read less often than servers.
final allResourcesProvider = FutureProvider.autoDispose<List<ResourceSummary>>((ref) async {
  ref.refreshEvery(const Duration(seconds: 30));
  return [for (final j in await ref.watch(apiProvider).getList('/resources')) ResourceSummary.fromJson(j)];
});

final allProjectsProvider = FutureProvider.autoDispose<List<ProjectSummary>>(
  (ref) async => [for (final j in await ref.watch(apiProvider).getList('/projects')) ProjectSummary.fromJson(j)],
);

/// Tag name by uuid.
final allTagsProvider = FutureProvider.autoDispose<List<({String uuid, String name})>>(
  (ref) async => [
    for (final j in await ref.watch(apiProvider).getList('/tags'))
      (uuid: j.str('uuid') ?? '', name: j.str('name') ?? ''),
  ],
);

/// True for errors that mean this Coolify, or this token, doesn't have the page at all.
bool isMissing(Object e) => e is ApiException && (e.kind == ApiErrorKind.notFound || e.kind == ApiErrorKind.forbidden);
