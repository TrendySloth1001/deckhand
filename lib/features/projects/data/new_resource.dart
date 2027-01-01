import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../../core/auth/session.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import 'projects_repository.dart';

/// Everything that can be created, in the order and words of the website.
enum NewType {
  publicGit(
    ResourceKind.application,
    '/applications/public',
    'Public Git repository',
    'Coolify builds it from source. No credentials needed.',
    LucideIcons.globe,
  ),
  githubApp(
    ResourceKind.application,
    '/applications/private-github-app',
    'Git repository with a GitHub App',
    'Public or private repositories, with automatic deployments and previews.',
    LucideIcons.folderGit2,
  ),
  giteaApp(
    ResourceKind.application,
    '/applications/private-gitea-app',
    'Git repository with a Gitea or Forgejo App',
    'Public or private repositories, with automatic deployments and previews.',
    LucideIcons.gitBranch,
  ),
  deployKey(
    ResourceKind.application,
    '/applications/private-deploy-key',
    'Private Git repository with a deploy key',
    'Cloned over SSH from any Git host. No automatic deployments.',
    LucideIcons.keyRound,
  ),
  dockerfile(
    ResourceKind.application,
    '/applications/dockerfile',
    'Dockerfile',
    'Paste a Dockerfile, without a Git repository.',
    LucideIcons.fileCode,
  ),
  dockerCompose(
    ResourceKind.service,
    '/services',
    'Docker Compose',
    'Paste a Compose file, without a Git repository.',
    LucideIcons.container,
  ),
  dockerImage(
    ResourceKind.application,
    '/applications/dockerimage',
    'Docker image',
    'A ready-made image from any registry.',
    LucideIcons.package,
  ),
  postgresql(
    ResourceKind.database,
    '/databases/postgresql',
    'PostgreSQL',
    'An extensible relational database.',
    LucideIcons.database,
  ),
  mysql(
    ResourceKind.database,
    '/databases/mysql',
    'MySQL',
    'A relational database for web applications.',
    LucideIcons.database,
  ),
  mariadb(
    ResourceKind.database,
    '/databases/mariadb',
    'MariaDB',
    'A drop-in replacement for MySQL.',
    LucideIcons.database,
  ),
  redis(
    ResourceKind.database,
    '/databases/redis',
    'Redis / Valkey',
    'An in-memory store for caching, queues and sessions.',
    LucideIcons.database,
  ),
  keydb(
    ResourceKind.database,
    '/databases/keydb',
    'KeyDB',
    'A multithreaded store that works like Redis.',
    LucideIcons.database,
  ),
  dragonfly(
    ResourceKind.database,
    '/databases/dragonfly',
    'Dragonfly',
    'An in-memory store that works like Redis and Memcached.',
    LucideIcons.database,
  ),
  mongodb(
    ResourceKind.database,
    '/databases/mongodb',
    'MongoDB',
    'Stores documents that look like JSON.',
    LucideIcons.database,
  ),
  clickhouse(
    ResourceKind.database,
    '/databases/clickhouse',
    'ClickHouse',
    'A column database for analytics.',
    LucideIcons.database,
  ),
  sqlite(
    ResourceKind.database,
    '/databases/sqlite',
    'SQLite',
    'A database in a single file. Experimental.',
    LucideIcons.database,
  ),
  oneClick(
    ResourceKind.service,
    '/services',
    'One-click service',
    'Search the ready-made services your Coolify offers.',
    LucideIcons.layoutGrid,
  );

  const NewType(this.kind, this.path, this.label, this.help, this.icon);
  final ResourceKind kind;
  final String path;
  final String label;
  final String help;
  final IconData icon;

  bool get isGit => switch (this) {
    publicGit || githubApp || giteaApp || deployKey => true,
    _ => false,
  };
}

/// A server and one of its Docker networks.
@immutable
class Place {
  const Place({
    required this.serverUuid,
    required this.server,
    required this.destinationUuid,
    required this.destination,
    required this.usable,
  });
  final String serverUuid;
  final String server;
  final String destinationUuid;
  final String destination;

  /// False when Coolify can't reach the server now.
  final bool usable;
}

/// What a create request needs to know about where the resource goes.
@immutable
class Target {
  const Target({required this.project, required this.environment, required this.place});
  final String project;
  final String environment;
  final Place place;

  Map<String, Object?> get fields => {
    'project_uuid': project,
    'environment_uuid': environment,
    'server_uuid': place.serverUuid,
    'destination_uuid': place.destinationUuid,
  };

  @override
  bool operator ==(Object other) =>
      other is Target &&
      other.project == project &&
      other.environment == environment &&
      other.place.serverUuid == place.serverUuid &&
      other.place.destinationUuid == place.destinationUuid;
  @override
  int get hashCode => Object.hash(project, environment, place.serverUuid, place.destinationUuid);
}

class NewResourceRepository {
  const NewResourceRepository(this._api, this._connection);
  final ApiClient _api;
  final Connection? _connection;

  /// Build servers are left out, as they can't run resources.
  Future<List<Place>> places() async {
    final [servers, destinations] = await Future.wait([_api.getList('/servers'), _api.getList('/destinations')]);
    return [
      for (final s in servers)
        if (!_builds(s))
          for (final d in destinations)
            if (d.str('server_uuid') == s.str('uuid'))
              Place(
                serverUuid: s.str('uuid') ?? '',
                server: s.str('name') ?? 'Server',
                destinationUuid: d.str('uuid') ?? '',
                destination: d.str('name') ?? d.str('network') ?? 'Destination',
                usable: s.boolean('is_usable') ?? s.object('settings')?.boolean('is_usable') ?? true,
              ),
    ];
  }

  bool _builds(Json server) {
    final settings = server.object('settings');
    return settings?.boolean('is_build_server') ?? settings?.str('server_role') == 'build';
  }

  /// Creates the resource and gives back its uuid.
  Future<String> create(NewType type, Target target, Map<String, Object?> values) async =>
      createdUuid(await _api.post(type.path, body: withoutNulls({...target.fields, ...values})));

  /// The names of the one-click services.
  ///
  /// Coolify has no route for them, but it names them all when it refuses a type it doesn't know. Nothing is created.
  Future<List<String>> serviceTypes(Target target) async {
    final connection = _connection;
    if (connection == null) throw const ApiException(ApiErrorKind.unauthenticated, 'Sign in first.');
    final api = ApiClient(baseUrl: connection.baseUrl, token: connection.token, adapter: _ReadsNotFound());
    try {
      final answer = await api.post('/services', body: {...target.fields, 'type': 'deckhand-list-of-services'});
      final types = answer is Map ? answer['valid_service_types'] : null;
      final names = switch (types) {
        final List l => l,
        final Map m => m.values,
        _ => const [],
      };
      if (names.isNotEmpty) return [for (final n in names) '$n']..sort();
      final said = answer is Map ? answer['message'] : null;
      throw ApiException(
        ApiErrorKind.notFound,
        said is String ? said : 'Coolify did not send its list of services.',
        status: 404,
      );
    } finally {
      api.close();
    }
  }
}

/// Lets a "not found" answer through with its body, which [ApiClient] would otherwise drop.
class _ReadsNotFound implements HttpClientAdapter {
  final _inner = IOHttpClientAdapter();

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? body, Future<void>? cancel) async {
    final answer = await _inner.fetch(options, body, cancel);
    if (answer.statusCode == 404) answer.statusCode = 200;
    return answer;
  }

  @override
  void close({bool force = false}) => _inner.close(force: force);
}

final newResourceRepositoryProvider = Provider(
  (ref) => NewResourceRepository(ref.watch(apiProvider), ref.watch(sessionProvider.select((s) => s.value?.active))),
);

final placesProvider = FutureProvider.autoDispose((ref) => ref.watch(newResourceRepositoryProvider).places());

final serviceTypesProvider = FutureProvider.autoDispose.family<List<String>, Target>(
  (ref, target) => ref.watch(newResourceRepositoryProvider).serviceTypes(target),
);
