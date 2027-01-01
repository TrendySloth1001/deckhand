import 'package:flutter/foundation.dart';

import '../../../core/api/json.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';

@immutable
class Project {
  const Project({required this.uuid, required this.name, this.description, this.environments = const []});

  factory Project.fromJson(Json j) => Project(
    uuid: j.str('uuid') ?? '',
    name: j.str('name') ?? 'Project',
    description: j.str('description'),
    environments: [for (final e in j.objects('environments')) ProjectEnvironment.fromJson(e)],
  );

  final String uuid;
  final String name;
  final String? description;

  /// Only filled when one project is loaded; the list leaves it out.
  final List<ProjectEnvironment> environments;
}

@immutable
class ProjectEnvironment {
  const ProjectEnvironment({required this.id, required this.uuid, required this.name, this.description});

  factory ProjectEnvironment.fromJson(Json j) => ProjectEnvironment(
    id: j.integer('id'),
    uuid: j.str('uuid') ?? '',
    name: j.str('name') ?? 'Environment',
    description: j.str('description'),
  );

  /// Resources name their environment by this number.
  final int? id;
  final String uuid;
  final String name;
  final String? description;
}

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

@immutable
class EnvironmentDetails {
  const EnvironmentDetails(this.environment, this.resources);
  final ProjectEnvironment environment;
  final List<ResourceItem> resources;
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
