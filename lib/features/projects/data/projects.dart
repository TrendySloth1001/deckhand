import 'package:flutter/foundation.dart';

import '../../../core/api/json.dart';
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

@immutable
class EnvironmentDetails {
  const EnvironmentDetails(this.environment, this.resources);
  final ProjectEnvironment environment;
  final List<ResourceItem> resources;
}
