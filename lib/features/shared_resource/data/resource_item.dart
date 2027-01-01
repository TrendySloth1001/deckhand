import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../../core/device/logos.dart';
import '../../../ui/ui.dart';
import '../resource_ref.dart';

/// Every resource of the team, as Coolify sends it. The answer is large, so all lists share this one request.
final resourcesJsonProvider = FutureProvider.autoDispose<List<Json>>((ref) {
  ref.refreshEvery(const Duration(seconds: 15));
  return ref.watch(apiProvider).getList('/resources');
});

final resourceItemsProvider = FutureProvider.autoDispose<List<ResourceItem>>(
  (ref) async => withRelatives([
    for (final j in await ref.watch(resourcesJsonProvider.future))
      ResourceItem.fromJson(j, j.str('type') ?? 'application'),
  ]),
);

/// Tells each app the addresses of the apps it belongs with, so that an API can have the logo of its website.
/// Apps belong together when they come from one repository, or are in one environment and share the first word
/// of their name, like `shop-api` and `shop-web`.
List<ResourceItem> withRelatives(List<ResourceItem> all) {
  String first(ResourceItem r) => r.name.toLowerCase().split(RegExp('[^a-z0-9]')).first;
  final apps = [
    for (final r in all)
      if (r.kind == ResourceKind.application) r,
  ];
  return [
    for (final r in all)
      if (r.kind != ResourceKind.application)
        r
      else
        r._with([
          for (final o in apps)
            if (o.uuid != r.uuid &&
                o.domain != null &&
                ((r.repository != null && r.repository == o.repository) ||
                    (r.environmentId != null &&
                        r.environmentId == o.environmentId &&
                        first(r).length > 2 &&
                        first(r) == first(o))))
              o.domain!,
        ]),
  ];
}

/// By uuid, read once. For finding an app's logo where its status isn't needed.
final resourcesOnceProvider = FutureProvider<Map<String, ResourceItem>>((ref) async {
  ref.watch(apiProvider);
  return {for (final r in await ref.read(resourceItemsProvider.future)) r.uuid: r};
});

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
    this.brand,
    this.repository,
    this.build,
    this.relatives = const [],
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
      brand: switch (kind) {
        ResourceKind.application => brandOf(j.str('docker_registry_image_name')),
        ResourceKind.service => j.str('service_type'),
        ResourceKind.database => type.replaceFirst('standalone-', ''),
      },
      status: ResourceStatus.parse(j.str('status')),
      environmentId: j.integer('environment_id'),
      description: j.str('description'),
      repository: kind != ResourceKind.application || j.str('build_pack') == 'dockerimage'
          ? null
          : j
                .str('git_repository')
                ?.replaceFirst(RegExp(r'^(https?://[^/]+/|git@[^:]+:|ssh://[^/]+/)'), '')
                .replaceFirst(RegExp(r'\.git$'), ''),
      build: switch (j.str('build_pack')) {
        'dockerfile' || 'dockercompose' || 'dockerimage' => 'docker',
        'static' => 'nginx',
        // Every service is a set of Docker containers.
        _ => kind == ResourceKind.service ? 'docker' : null,
      },
      domain:
          (j.str('fqdn') ??
                  _composeDomain(j.str('docker_compose_domains')) ??
                  j.objects('applications').map((a) => a.str('fqdn')).nonNulls.firstOrNull)
              ?.split(',')
              .first
              .trim()
              .replaceFirst(RegExp('^https?://'), ''),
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

  /// The product it runs, as Coolify names its logo: `postgresql`, `plausible`.
  final String? brand;

  /// Null for an image, which Coolify gives a repository that isn't its own.
  final String? repository;

  /// How it is built when that has a logo of its own: `docker` or `nginx`.
  final String? build;

  /// Addresses of apps that belong with this one.
  final List<String> relatives;

  ResourceItem _with(List<String> relatives) => ResourceItem(
    kind: kind,
    uuid: uuid,
    name: name,
    type: type,
    status: status,
    environmentId: environmentId,
    description: description,
    domain: domain,
    brand: brand,
    repository: repository,
    build: build,
    relatives: relatives,
    server: server,
  );

  /// Only known when the token may read secrets.
  final String? server;

  bool get healthy => status.running && status.tone == Tone.success;

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    return q.isEmpty ||
        [name, type, status.label, description, domain, server].any((v) => v != null && v.toLowerCase().contains(q));
  }
}

/// Compose apps keep a domain for each part, as `{"web": {"domain": "https://…"}}` in text.
String? _composeDomain(String? text) =>
    text == null ? null : RegExp(r'"domain"\s*:\s*"(https?:[^"]+)"').firstMatch(text)?[1]?.replaceAll(r'\/', '/');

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
