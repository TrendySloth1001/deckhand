import 'package:flutter/foundation.dart';

import '../../../core/api/json.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';

/// One container of a service, as used in providers and routes.
@immutable
class PartKey {
  const PartKey({required this.service, required this.uuid, required this.database});
  final String service;
  final String uuid;
  final bool database;

  /// Its part of the address after /services/{uuid}/
  String get subPath => '${database ? 'databases' : 'applications'}/$uuid';
  String get api => '/services/$service/$subPath';
  String get route => api;

  @override
  bool operator ==(Object other) => other is PartKey && other.api == api;
  @override
  int get hashCode => api.hashCode;
}

/// An application or a database inside a service.
class ServicePart {
  ServicePart(this.json, {required String service, required bool database})
    : key = PartKey(service: service, uuid: json.str('uuid') ?? '', database: database);

  final Json json;
  final PartKey key;

  bool get isDatabase => key.database;

  /// The name in the compose file.
  String get composeName => json.str('name') ?? 'unnamed';
  String get name => json.str('human_name') ?? composeName;
  String? get image => json.str('image');
  String get containerName => '$composeName-${key.service}';
  bool get excluded => json.boolean('exclude_from_status') ?? false;
  bool get notInCompose => json.boolean('is_removed_from_compose') ?? false;
  bool get hitRestartLimit => json.boolean('restart_limit_reached') ?? false;
  bool get isPublic => json.boolean('is_public') ?? false;

  ResourceStatus get status => notInCompose
      ? const ResourceStatus('Not in compose file', Tone.neutral)
      : ResourceStatus.parse(json.str('status') ?? 'exited');
  bool get isUnhealthy => (json.str('status') ?? '').contains('unhealthy');

  String? get domains => isDatabase ? null : json.str('url') ?? json.str('fqdn');
  List<String> get links => splitList(domains).where(isWebLink).toList();

  DatabaseEngine get engine => DatabaseEngine.of(json.str('custom_type') ?? image);
}

enum DatabaseEngine {
  postgres,
  mysql,
  mongo,

  /// Coolify can't restore into these.
  cache,
  other;

  static DatabaseEngine of(String? image) {
    final s = (image ?? '').toLowerCase();
    bool has(List<String> names) => names.any(s.contains);
    if (has(['redis', 'keydb', 'dragonfly', 'valkey', 'clickhouse'])) return cache;
    if (has(['postgres', 'postgis', 'pgvector', 'timescale'])) return postgres;
    if (has(['mysql', 'mariadb'])) return mysql;
    if (has(['mongo'])) return mongo;
    return other;
  }
}

class Service {
  Service(this.json);
  final Json json;

  String get uuid => json.str('uuid') ?? '';
  String get name => json.str('name') ?? 'Service';
  String? get rawStatus => json.str('status');
  ResourceStatus get status => ResourceStatus.parse(rawStatus ?? 'exited');
  bool get isDegraded => (rawStatus ?? '').startsWith('degraded');
  bool get serverReachable => json.boolean('server_status') ?? true;
  int? get environmentId => json.integer('environment_id');

  /// Absent when the token can't read secrets.
  String? get composeRaw => json.str('docker_compose_raw');
  String? get composeGenerated => json.str('docker_compose');

  Json? get server => json.object('destination')?.object('server');

  late final List<ServicePart> applications = _parts('applications', database: false);
  late final List<ServicePart> databases = _parts('databases', database: true);
  List<ServicePart> get parts => [...applications, ...databases];

  /// The parts that make the whole service unhealthy.
  List<ServicePart> get troubled => [
    for (final p in parts)
      if (!p.excluded && !p.notInCompose && !p.status.changing && (!p.status.running || p.isUnhealthy)) p,
  ];

  List<String> get links => {for (final p in applications) ...p.links}.toList();

  ResourceRef ref([ServicePlace? place]) => ResourceRef(
    kind: ResourceKind.service,
    uuid: uuid,
    name: name,
    serverUuid: server?.str('uuid') ?? place?.serverUuid,
    projectUuid: place?.projectUuid,
    environment: place?.environment,
  );

  List<ServicePart> _parts(String key, {required bool database}) => [
    for (final j in json.objects(key)) ServicePart(j, service: uuid, database: database),
  ];
}

/// Where a service lives. Coolify's answer for a service only has numeric ids.
@immutable
class ServicePlace {
  const ServicePlace({this.projectUuid, this.project, this.environment, this.serverUuid});
  final String? projectUuid;
  final String? project;
  final String? environment;
  final String? serverUuid;
}

List<String> splitList(String? text) => [
  for (final s in (text ?? '').split(RegExp(r'[,\n]')))
    if (s.trim().isNotEmpty) s.trim(),
];

bool isWebLink(String url) {
  final u = Uri.tryParse(url);
  return u != null && (u.scheme == 'https' || u.scheme == 'http') && u.host.isNotEmpty;
}
