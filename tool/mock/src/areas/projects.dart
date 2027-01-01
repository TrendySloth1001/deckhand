import '../core/api.dart';
import '../core/serialize.dart';
import '../core/store.dart';
import '../core/validate.dart';
import '../data/factories.dart';
import 'lookup.dart';

void registerProjects(Api api) {
  api.get(
    '/projects',
    (c) => [
      for (final row in c.store.projects)
        {
          for (final key in ['id', 'uuid', 'name', 'description']) key: row[key],
        },
    ],
  );
  api.get('/projects/{uuid}', (c) {
    final project = findProject(c);
    return {
      ...clean(project),
      'environments': [for (final row in environmentsOf(c.store, project)) clean(row)],
    };
  });
  api.post('/projects', (c) {
    c.requireJson();
    validate(
      c.body,
      {'name': 'required|string|min:3|max:255|name', 'description': 'nullable|string'},
      allowed: ['name', 'description'],
      plainMessages: true,
    );
    final project = newProject(c.store, name: '${c.body['name']}', description: c.body['description'] as String?);
    // Coolify makes the first environment itself.
    newEnvironment(c.store, project, name: 'production');
    c.audit('api.project.created', type: 'project', resource: project);
    return c.json({'uuid': project['uuid']}, 201);
  });
  api.patch('/projects/{uuid}', (c) {
    c.requireJson();
    validate(
      c.body,
      {'name': 'string|min:3|max:255|name', 'description': 'nullable|string'},
      allowed: ['name', 'description'],
      plainMessages: true,
    );
    final project = findProject(c);
    project.addAll(c.body);
    c.store.touch(project);
    c.audit('api.project.updated', type: 'project', resource: project);
    return c.json({'uuid': project['uuid'], 'name': project['name'], 'description': project['description']}, 201);
  });
  api.delete('/projects/{uuid}', (c) {
    final project = findProject(c);
    if (c.store.resources.any((row) => c.store.projectOf(row) == project)) {
      c.fail(400, 'Project has resources, so it cannot be deleted.');
    }
    c.store.environments.removeWhere((row) => row['project_id'] == project['id']);
    c.store.projects.remove(project);
    c.audit('api.project.deleted', type: 'project', resource: project);
    return {'message': 'Project deleted.'};
  });

  api.get(
    '/projects/{uuid}/environments',
    (c) => [
      for (final row in environmentsOf(c.store, findProject(c)))
        {'id': row['id'], 'uuid': row['uuid'], 'name': row['name']},
    ],
  );
  api.get('/projects/{uuid}/{environment_name_or_uuid}', _details);
  api.post('/projects/{uuid}/environments', (c) {
    c.requireJson();
    validate(c.body, {'name': 'required|string|min:3|max:255|name'}, allowed: ['name'], plainMessages: true);
    final project = findProject(c);
    _checkName(c, project);
    final environment = newEnvironment(c.store, project, name: '${c.body['name']}');
    c.audit('api.project.environment_created', type: 'environment', resource: environment);
    return c.json({'uuid': environment['uuid']}, 201);
  });
  api.patch('/projects/{uuid}/environments/{environment_name_or_uuid}', (c) {
    c.requireJson();
    validate(
      c.body,
      {'name': 'string|min:3|max:255|name', 'description': 'nullable|string'},
      allowed: ['name', 'description'],
      plainMessages: true,
    );
    final project = findProject(c);
    final environment = findEnvironment(c, project);
    _checkName(c, project, except: environment);
    environment.addAll(c.body);
    c.store.touch(environment);
    c.audit('api.project.environment_updated', type: 'environment', resource: environment);
    return {'uuid': environment['uuid'], 'name': environment['name'], 'description': environment['description']};
  });
  api.delete('/projects/{uuid}/environments/{environment_name_or_uuid}', (c) {
    final environment = findEnvironment(c, findProject(c));
    if (c.store.resources.any((row) => c.store.environmentOf(row) == environment)) {
      c.fail(400, 'Environment has resources, so it cannot be deleted.');
    }
    c.store.environments.remove(environment);
    c.audit('api.project.environment_deleted', type: 'environment', resource: environment);
    return {'message': 'Environment deleted.'};
  });
}

void _checkName(Ctx c, Row project, {Row? except}) {
  final taken = environmentsOf(c.store, project).any((row) => row != except && row['name'] == c.body['name']);
  if (taken) c.fail(409, 'Environment with this name already exists.');
}

/// Like the real controller, this leaves out KeyDB, Dragonfly, ClickHouse and SQLite
/// databases. They are only in `GET /databases`.
Object? _details(Ctx c) {
  final environment = findEnvironment(c, findProject(c));
  bool here(Row row) => row['environment_id'] == environment['id'];
  List<Row> databases(String engine) => [
    for (final row in c.store.databases)
      if (here(row) && row['database_type'] == 'standalone-$engine') databaseJson(c, row),
  ];
  return {
    ...clean(environment),
    'applications': [
      for (final row in c.store.applications)
        if (here(row)) applicationJson(c, row),
    ],
    'postgresqls': databases('postgresql'),
    'redis': databases('redis'),
    'mongodbs': databases('mongodb'),
    'mysqls': databases('mysql'),
    'mariadbs': databases('mariadb'),
    'services': [
      for (final row in c.store.services)
        if (here(row)) serviceJson(c, row),
    ],
  };
}
