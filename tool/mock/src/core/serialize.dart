import 'api.dart';
import 'store.dart';

/// Copies a row for the answer: without the keys of the pretend server and [hide], and
/// with id, uuid, name and description first and the dates last, as Coolify sorts them.
Row clean(Row row, {Iterable<String> hide = const []}) {
  const first = ['id', 'uuid', 'name', 'description'];
  const last = ['created_at', 'updated_at'];
  final hidden = hide.toSet();
  final keys = row.keys.where((key) => !key.startsWith('_') && !hidden.contains(key)).toList()..sort();
  return {
    for (final key in first)
      if (keys.contains(key)) key: row[key],
    for (final key in keys)
      if (!first.contains(key) && !last.contains(key)) key: row[key],
    for (final key in last)
      if (keys.contains(key)) key: row[key],
  };
}

/// Commands and configuration that only `read:sensitive` may see.
const _applicationSecrets = [
  'install_command',
  'build_command',
  'start_command',
  'pre_deployment_command',
  'post_deployment_command',
  'docker_compose_custom_start_command',
  'docker_compose_custom_build_command',
  'health_check_command',
  'custom_docker_run_options',
  'custom_nginx_configuration',
  'custom_labels',
  'dockerfile',
  'docker_compose',
  'docker_compose_raw',
  'manual_webhook_secret_bitbucket',
  'manual_webhook_secret_gitea',
  'manual_webhook_secret_github',
  'manual_webhook_secret_gitlab',
  'http_basic_auth_password',
  'private_key_id',
];

const _databaseSecrets = [
  'internal_db_url',
  'external_db_url',
  'init_scripts',
  'custom_docker_run_options',
  'postgres_password',
  'postgres_conf',
  'dragonfly_password',
  'redis_password',
  'redis_conf',
  'mongo_initdb_root_password',
  'mongo_conf',
  'keydb_password',
  'keydb_conf',
  'clickhouse_admin_password',
  'mysql_password',
  'mysql_root_password',
  'mysql_conf',
  'mariadb_password',
  'mariadb_root_password',
  'mariadb_conf',
];

const serverSettingSecrets = [
  'sentinel_token',
  'sentinel_custom_url',
  'logdrain_newrelic_license_key',
  'logdrain_axiom_api_key',
  'logdrain_custom_config',
  'logdrain_custom_config_parser',
  'patch_check_result',
  'patch_check_error',
  'geoip_maxmind_license_key',
];

Row serverSettings(Ctx c, Row server) {
  final settings = server['settings']! as Row;
  return clean(settings, hide: c.sensitive ? const [] : serverSettingSecrets)
    ..['is_build_server'] = settings['server_role'] == 'build';
}

/// A server without its numeric id, which Coolify hides.
Row serverJson(Ctx c, Row server) {
  final json = clean(server, hide: ['id', 'settings']);
  if (!c.sensitive) {
    json['proxy'] = {...json['proxy']! as Row}..remove('last_saved_proxy_configuration');
  }
  json['settings'] = serverSettings(c, server);
  return json;
}

Row destinationWithServer(Ctx c, Row resource) => {
  ...clean(c.store.destinationOf(resource)),
  'server': {...serverJson(c, c.store.serverOf(resource)), 'id': c.store.serverOf(resource)['id']},
};

/// [detail] is the single resource, which has its settings; the list does not.
Row applicationJson(Ctx c, Row app, {bool detail = false}) => {
  ...clean(app, hide: ['id', if (!c.sensitive) ..._applicationSecrets]),
  'server_status': c.store.isFunctional(c.store.serverOf(app)),
  if (detail) 'settings': clean(app['_settings']! as Row),
  if (c.sensitive) 'destination': destinationWithServer(c, app),
};

Row databaseJson(Ctx c, Row database, {bool detail = false}) => {
  ...clean({...database, ...databaseUrls(c.store, database)}, hide: ['id', if (!c.sensitive) ..._databaseSecrets]),
  'server_status': c.store.isFunctional(c.store.serverOf(database)),
  if (detail) ...{
    'environment': {...clean(c.store.environmentOf(database)), 'project': clean(c.store.projectOf(database))},
  },
  if (detail || c.sensitive) 'destination': destinationWithServer(c, database),
};

/// The connection strings of a database.
Row databaseUrls(Store store, Row db) {
  final type = db['database_type']! as String;
  final engine = type.replaceFirst('standalone-', '');
  final String login;
  final String path;
  final int port;
  switch (engine) {
    case 'postgresql':
      login = '${db['postgres_user']}:${db['postgres_password']}';
      path = '/${db['postgres_db']}';
      port = 5432;
    case 'mysql':
      login = '${db['mysql_user']}:${db['mysql_password']}';
      path = '/${db['mysql_database']}';
      port = 3306;
    case 'mariadb':
      login = '${db['mariadb_user']}:${db['mariadb_password']}';
      path = '/${db['mariadb_database']}';
      port = 3306;
    case 'mongodb':
      login = '${db['mongo_initdb_root_username']}:${db['mongo_initdb_root_password']}';
      path = '/?directConnection=true';
      port = 27017;
    case 'clickhouse':
      login = '${db['clickhouse_admin_user']}:${db['clickhouse_admin_password']}';
      path = '/${db['clickhouse_db']}';
      port = 9000;
    case 'sqlite':
      return {'internal_db_url': null, 'external_db_url': null};
    default:
      login = 'default:${db['${engine}_password']}';
      path = '/0';
      port = 6379;
  }
  final scheme = switch (engine) {
    'postgresql' => 'postgres',
    'mariadb' => 'mysql',
    'keydb' || 'dragonfly' => 'redis',
    _ => engine,
  };
  final public = db['is_public'] == true && db['public_port'] != null;
  return {
    'internal_db_url': '$scheme://$login@${db['uuid']}:$port$path',
    'external_db_url': public ? '$scheme://$login@${store.serverOf(db)['ip']}:${db['public_port']}$path' : null,
  };
}

Row serviceJson(Ctx c, Row service, {bool detail = false}) => {
  ...clean(
    service,
    hide: [
      'id',
      if (!c.sensitive) ...['docker_compose', 'docker_compose_raw'],
    ],
  ),
  'status': serviceStatus(service),
  'server_status': c.store.isFunctional(c.store.serverOf(service)),
  if (detail) ...{
    'applications': [for (final row in subApps(service)) clean(row)],
    'databases': [for (final row in subDatabases(service)) clean(row)],
  },
  if (c.sensitive) 'destination': destinationWithServer(c, service),
};

List<Row> subApps(Row service) => service['_applications']! as List<Row>;
List<Row> subDatabases(Row service) => service['_databases']! as List<Row>;

/// The status of a service is made from its containers.
String serviceStatus(Row service) {
  final states = {
    for (final row in [...subApps(service), ...subDatabases(service)])
      if (row['exclude_from_status'] != true) '${row['status']}',
  };
  if (states.isEmpty) return 'exited';
  if (states.length == 1) return states.first;
  if (states.any((state) => state.startsWith('restarting'))) {
    return 'restarting:unhealthy';
  }
  if (states.any((state) => state.startsWith('starting'))) {
    return 'starting:unknown';
  }
  if (states.every((state) => state.startsWith('running'))) {
    return states.any((state) => state.endsWith('unhealthy')) ? 'running:unhealthy' : 'running:unknown';
  }
  return 'degraded:unhealthy';
}

String statusOf(Row resource) =>
    resource.containsKey('_applications') ? serviceStatus(resource) : '${resource['status']}';

/// `type()` of the model: application, service or standalone-….
String typeOf(Row resource) =>
    resource.containsKey('_applications') ? 'service' : '${resource['database_type'] ?? 'application'}';

/// The value is hidden without `read:sensitive`, and always when it is shown once.
Row envJson(Ctx c, Row env) => clean(
  env,
  hide: [
    'id',
    'resourceable_type',
    'resourceable_id',
    if (!c.sensitive || env['is_shown_once'] == true) ...['value', 'real_value'],
  ],
);

Row tagJson(Row tag) => {
  'uuid': tag['uuid'],
  'name': tag['name'],
  'created_at': tag['created_at'],
  'updated_at': tag['updated_at'],
};
