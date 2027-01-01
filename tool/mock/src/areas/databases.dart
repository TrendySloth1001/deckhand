import 'dart:convert';

import '../core/api.dart';
import '../core/deployments.dart';
import '../core/logs.dart';
import '../core/serialize.dart';
import '../core/store.dart';
import '../core/validate.dart';
import '../data/factories.dart';
import 'database_backups.dart';
import 'imports.dart';
import 'lookup.dart';
import 'shared/tags.dart';

const _common = {
  'name': 'string|min:3|max:255|name',
  'description': 'nullable|string',
  'image': 'string|max:255',
  'limits_memory': 'string',
  'limits_memory_swap': 'string',
  'limits_memory_swappiness': 'numeric',
  'limits_memory_reservation': 'string',
  'limits_cpus': 'string',
  'limits_cpuset': 'nullable|string',
  'limits_cpu_shares': 'numeric',
  'instant_deploy': 'boolean',
};
const _public = {
  'is_public': 'boolean',
  'public_port': 'numeric|nullable',
  'public_port_timeout': 'integer|nullable|min:1',
};
const _place = {
  'project_uuid': 'required|string',
  'environment_name': 'string|nullable',
  'environment_uuid': 'string|nullable',
  'server_uuid': 'required|string',
  'destination_uuid': 'string',
  'tags': 'array|nullable',
};
const _engineFields = {
  'postgresql': [
    'postgres_user',
    'postgres_password',
    'postgres_db',
    'postgres_initdb_args',
    'postgres_host_auth_method',
    'postgres_conf',
  ],
  'mysql': ['mysql_root_password', 'mysql_password', 'mysql_user', 'mysql_database', 'mysql_conf'],
  'mariadb': ['mariadb_conf', 'mariadb_root_password', 'mariadb_user', 'mariadb_password', 'mariadb_database'],
  'mongodb': ['mongo_conf', 'mongo_initdb_root_username', 'mongo_initdb_root_password', 'mongo_initdb_database'],
  'redis': ['redis_password', 'redis_conf'],
  'keydb': ['keydb_password', 'keydb_conf'],
  'dragonfly': ['dragonfly_password'],
  'clickhouse': ['clickhouse_admin_user', 'clickhouse_admin_password'],
  'sqlite': ['sqlite_databases'],
};

void registerDatabases(Api api) {
  api.get(
    '/databases',
    (c) => [
      for (final row in c.store.databases) {...databaseJson(c, row), 'backup_configs': backupSummaries(c, row)},
    ],
  );
  for (final engine in _engineFields.keys) {
    api.post('/databases/$engine', (c) => _create(c, engine));
  }
  api.get('/databases/{uuid}', (c) => databaseJson(c, findDatabase(c), detail: true));
  api.patch('/databases/{uuid}', _update);
  api.delete('/databases/{uuid}', (c) {
    final database = findDatabase(c);
    removeResource(c.store, database);
    c.audit('api.database.deleted', type: 'database', resource: database);
    return {'message': 'Database deletion request queued.'};
  });
  api.get('/databases/{uuid}/logs', (c) {
    final database = findDatabase(c);
    if (!'${database['status']}'.startsWith('running')) {
      c.fail(400, 'Database is not running.');
    }
    return containerLogs(c, database);
  });
  _actions(api);
  registerBackups(api);
  registerImports(api, '/databases/{uuid}/imports', findDatabase);
}

/// The engine's configuration files have to be base64; they are stored decoded.
void _decodeConf(Ctx c) {
  for (final field in c.body.keys.where((key) => key.endsWith('_conf'))) {
    try {
      c.body[field] = utf8.decode(base64.decode('${c.body[field]}'));
    } on FormatException {
      throw ApiError.invalid({
        field: ['The $field should be base64 encoded.'],
      });
    }
  }
}

void _checkPort(Ctx c, Row server, {Row? except}) {
  final port = int.tryParse('${c.body['public_port']}');
  if (port == null) return;
  if (port < 1024 || port > 65535) {
    throw ApiError.invalid({
      'public_port': ['The public port should be between 1024 and 65535.'],
    });
  }
  if (c.boolean('is_public') &&
      c.store.databases.any(
        (row) =>
            row != except && row['is_public'] == true && row['public_port'] == port && c.store.serverOf(row) == server,
      )) {
    c.fail(400, 'Public port already used by another database.');
  }
}

Object? _create(Ctx c, String engine) {
  c.requireInstantDeploy();
  c.requireJson();
  final every = {
    ..._common.keys,
    ..._public.keys,
    ..._place.keys,
    for (final fields in _engineFields.values) ...fields,
  };
  final unknown = c.body.keys.where((field) => !every.contains(field)).toList();
  if (unknown.isNotEmpty) {
    // Only here `errors` is a list with the names of the fields: the real controller
    // adds them to a plain collection, which drops the messages.
    throw ApiError(422, {'message': 'Validation failed.', 'errors': unknown});
  }
  final (:environment, :destination) = findPlace(c, missingEnvironmentStatus: 422);
  final rules = {..._common, if (engine != 'sqlite') ..._public, ..._place, ...each(_engineFields[engine]!, 'string')};
  for (final field in rules.keys) {
    // Coolify takes numbers for the limits that are texts.
    if (field.startsWith('limits_') && c.body[field] is num) {
      c.body[field] = '${c.body[field]}';
    }
  }
  validate(c.body, rules, allowed: rules.keys);
  _decodeConf(c);
  final database = newDatabase(
    c.store,
    engine: engine,
    name: c.filled('name') ? '${c.body['name']}' : '$engine-database-${c.store.newUuid()}',
    environment: environment,
    destination: destination,
  );
  _checkPort(c, c.store.serverOf(database));
  _apply(c, database);
  if (database['public_port'] == null) database['is_public'] = false;
  (database['_storages']! as List<Row>).add(
    newVolume(c.store, database, name: '$engine-data-${database['uuid']}', path: '/data'),
  );
  c.store.databases.add(database);
  attachTags(c, database, c.body['tags'] as List<Object?>? ?? const []);
  if (c.boolean('instant_deploy')) startLater(c.store, [database]);
  c.audit('api.database.created', type: 'database', resource: database);
  final urls = databaseUrls(c.store, database);
  return c.json({
    'uuid': database['uuid'],
    if (c.sensitive && engine != 'sqlite') ...{
      'internal_db_url': urls['internal_db_url'],
      'external_db_url': ?urls['external_db_url'],
    },
  }, 201);
}

void _apply(Ctx c, Row database) {
  for (final entry in c.body.entries) {
    if (database.containsKey(entry.key)) database[entry.key] = entry.value;
  }
  if (database['public_port'] case final Object port) {
    database['public_port'] = int.tryParse('$port');
  }
  c.store.touch(database);
}

const _health = {
  'health_check_enabled': 'boolean',
  'health_check_interval': 'integer|min:1',
  'health_check_timeout': 'integer|min:1',
  'health_check_retries': 'integer|min:1',
  'health_check_start_period': 'integer|min:0',
};

Object? _update(Ctx c) {
  c.requireJson();
  const extra = ['redact_all_env_values_in_logs', 'include_coolify_default_variables', 'is_log_drain_enabled'];
  validate(c.body, {
    ..._common,
    ..._public,
    'public_port': 'numeric|nullable|min:1024|max:65535',
    ..._health,
    ...each(extra, 'boolean'),
  });
  final database = findDatabase(c);
  c.requireInstantDeploy();
  final server = c.store.serverOf(database);
  if (c.boolean('is_log_drain_enabled') &&
      !(server['settings']! as Row).entries.any(
        (entry) => entry.key.startsWith('is_logdrain_') && entry.value == true,
      )) {
    throw ApiError.invalid({
      'is_log_drain_enabled': ['Log drain is not enabled on the server. Enable it on the server first.'],
    });
  }
  if (c.has('is_public') && c.body['is_public'] != database['is_public']) {
    c.requireDeploy(
      'Making a database public or private starts or stops its proxy on the server, so it needs a token with the deploy permission.',
    );
  }
  final public = c.boolean('is_public', database['is_public'] == true);
  final port = c.has('public_port') ? c.body['public_port'] : database['public_port'];
  if ((c.has('is_public') || c.has('public_port')) && public && port == null) {
    throw ApiError.invalid({
      'public_port': ['A public port is required when the database is public.'],
    });
  }
  _checkPort(c, server, except: database);
  final engine = '${database['database_type']}'.replaceFirst('standalone-', '');
  validate(
    c.body,
    each(_engineFields[engine]!, 'string'),
    allowed: {..._common.keys, ..._public.keys, ..._health.keys, ...extra, ..._engineFields[engine]!},
  );
  _decodeConf(c);
  _apply(c, database);
  if (c.boolean('instant_deploy')) {
    startLater(c.store, [database], restart: true);
  }
  c.audit('api.database.updated', type: 'database', resource: database);
  return {'message': 'Database updated.'};
}

void _actions(Api api) {
  void start(Ctx c, Row database, {required bool restart}) {
    if (!c.store.isFunctional(c.store.serverOf(database))) {
      c.fail(422, 'Server is not functional.');
    }
    if (database['_busy'] == true) {
      c.fail(409, 'Another operation of this database is in progress.');
    }
    database['_busy'] = true;
    c.store.after(const Duration(milliseconds: 3500), () => database['_busy'] = false);
    startLater(c.store, [database], restart: restart);
    c.audit('api.database.${restart ? 'restarted' : 'started'}', type: 'database', resource: database);
  }

  api.post('/databases/{uuid}/start', (c) {
    final database = findDatabase(c);
    if ('${database['status']}'.contains('running')) {
      c.fail(400, 'Database is already running.');
    }
    start(c, database, restart: false);
    return {'message': 'Database starting request queued.'};
  });
  api.post('/databases/{uuid}/restart', (c) {
    start(c, findDatabase(c), restart: true);
    return {'message': 'Database restarting request queued.'};
  });
  api.post('/databases/{uuid}/stop', (c) {
    final database = findDatabase(c);
    if ('${database['status']}'.contains('exited')) {
      c.fail(400, 'Database is already stopped.');
    }
    stopLater(c.store, [database]);
    c.audit('api.database.stopped', type: 'database', resource: database);
    return {'message': 'Database stopping request queued.'};
  });
}
