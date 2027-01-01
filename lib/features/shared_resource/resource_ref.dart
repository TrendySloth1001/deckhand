import 'package:flutter/foundation.dart';

enum ResourceKind {
  application('applications'),
  database('databases'),
  service('services');

  const ResourceKind(this.path);

  /// Its part of the API address, for example /applications/{uuid}/envs
  final String path;
}

/// Points at one resource. The sections load what they need from this.
@immutable
class ResourceRef {
  const ResourceRef({
    required this.kind,
    required this.uuid,
    required this.name,
    this.serverUuid,
    this.projectUuid,
    this.environment,
  });
  final ResourceKind kind;
  final String uuid;
  final String name;
  final String? serverUuid;
  final String? projectUuid;
  final String? environment;

  String get api => '/${kind.path}/$uuid';

  @override
  bool operator ==(Object other) => other is ResourceRef && other.kind == kind && other.uuid == uuid;
  @override
  int get hashCode => Object.hash(kind, uuid);
}
