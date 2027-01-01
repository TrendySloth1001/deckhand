import 'dart:convert';

import '../core/api.dart';
import '../core/deployments.dart';
import '../core/logs.dart';
import '../core/serialize.dart';
import '../core/store.dart';
import '../core/validate.dart';
import '../data/factories.dart';
import 'imports.dart';
import 'lookup.dart';
import 'shared/tags.dart';

/// The one-click services this pretend server knows.
const _templates = {
  'docker-registry': 'registry:3',
  'grafana': 'grafana/grafana-oss:12.0.0',
  'n8n': 'n8nio/n8n:1.100.0',
  'plausible': 'plausible/community-edition:v3',
  'uptime-kuma': 'louislam/uptime-kuma:1',
  'vaultwarden': 'vaultwarden/server:1.34.1',
};

const _rules = {
  'name': 'string|min:3|max:255|name',
  'description': 'nullable|string',
  'instant_deploy': 'boolean',
  'docker_compose_raw': 'string|nullable',
  'connect_to_docker_network': 'boolean',
  'urls': 'array|nullable',
  'force_domain_override': 'boolean',
  'is_container_label_escape_enabled': 'boolean',
  'redact_all_env_values_in_logs': 'boolean',
};
const _flags = [
  'connect_to_docker_network',
  'is_container_label_escape_enabled',
  'redact_all_env_values_in_logs',
  'include_coolify_default_variables',
];

void registerServices(Api api) {
  api.get('/services', (c) => [for (final row in c.store.services) serviceJson(c, row)]);
  api.post('/services', _create);
  api.get('/services/{uuid}', (c) => serviceJson(c, findService(c), detail: true));
  api.patch('/services/{uuid}', _update);
  api.delete('/services/{uuid}', (c) {
    final service = findService(c);
    if (c.boolean('delete_from_coolify_only')) {
      c.fail(
        422,
        'The delete_from_coolify_only parameter is no longer supported. Nothing was deleted. Send the request without it: Coolify removes the service also when the server is not reachable.',
      );
    }
    removeResource(c.store, service);
    c.audit('api.service.deleted', type: 'service', resource: service);
    return {'message': 'Service deletion request queued.'};
  });
  api.get('/services/{uuid}/logs', (c) {
    final name = c.q('sub_service_name');
    if (name == null) c.fail(400, 'Sub service name is required.');
    final service = findService(c);
    final part = partsOf(service).where((row) => row['name'] == name).firstOrNull;
    if (part == null || !_running(part)) c.fail(404, 'Container not found.');
    return containerLogs(c, part);
  });
  api.post('/services/{uuid}/start', (c) {
    final service = findService(c);
    if (serviceStatus(service).contains('running')) {
      c.fail(400, 'Service is already running.');
    }
    startLater(c.store, partsOf(service));
    c.audit('api.service.deployed', type: 'service', resource: service);
    return {'message': 'Service starting request queued.'};
  });
  api.post('/services/{uuid}/restart', (c) {
    final service = findService(c);
    startLater(c.store, partsOf(service), restart: true);
    c.audit('api.service.restarted', type: 'service', resource: service);
    return {'message': 'Service restarting request queued.'};
  });
  api.post('/services/{uuid}/stop', (c) {
    final service = findService(c);
    if (serviceStatus(service).contains('exited')) {
      c.fail(400, 'Service is already stopped.');
    }
    stopLater(c.store, partsOf(service));
    c.audit('api.service.stopped', type: 'service', resource: service);
    return {'message': 'Service stopping request queued.'};
  });
  _parts(api, application: true);
  _parts(api, application: false);
  registerImports(api, '/services/{uuid}/databases/{database_uuid}/imports', (c) {
    final service = c.store.find(c.store.services, c.p('uuid'));
    return (service == null ? null : c.store.find(subDatabases(service), c.p('database_uuid'))) ??
        c.fail(404, 'Service database not found.');
  });
}

bool _running(Row part) => !'${part['status']}'.startsWith('exited');

String _decodeCompose(Ctx c) {
  Never invalid(String message) => throw ApiError.invalid({
    'docker_compose_raw': [message],
  });
  final String text;
  try {
    text = utf8.decode(base64.decode('${c.body['docker_compose_raw']}'));
  } on FormatException {
    invalid('The docker_compose_raw should be base64 encoded.');
  }
  if (!RegExp(r'^services:', multiLine: true).hasMatch(text)) {
    invalid('Docker Compose file must contain a "services" section.');
  }
  return text;
}

/// Makes the containers from the compose file: every `name:` under `services:` and its
/// image. Enough for test files; this is no YAML parser.
void _parse(Store store, Row service, String compose) {
  final old = {for (final row in partsOf(service)) row['name']: row};
  final apps = <Row>[];
  final databases = <Row>[];
  String? name;
  var inside = false;
  for (final line in compose.split('\n')) {
    if (RegExp(r'^\S').hasMatch(line)) inside = line.startsWith('services:');
    if (!inside) continue;
    name = RegExp(r'^ {2}([\w.-]+):\s*$').firstMatch(line)?[1] ?? name;
    final image = RegExp('^ {4}image:\\s*["\']?([^"\'\\s]+)').firstMatch(line)?[1];
    if (name == null || image == null) continue;
    final database = RegExp('postgres|mysql|mariadb|mongo|redis|keydb|clickhouse').hasMatch(image);
    final part =
        old[name] ??
        (database
            ? newServiceDatabase(store, service, name: name, image: image)
            : newServiceApplication(store, service, name: name, image: image));
    part['image'] = image;
    (database ? databases : apps).add(part);
  }
  service['_applications'] = apps;
  service['_databases'] = databases;
}

void _applyUrls(Ctx c, Row service) {
  final urls = (c.body['urls'] as List<Object?>? ?? const []).cast<Row>();
  for (final item in urls) {
    final name = item['name'];
    final app = subApps(service).where((row) => row['name'] == name).firstOrNull;
    if (app == null) {
      throw ApiError.invalid({
        'urls': ["Service container with '$name' not found."],
      });
    }
    checkDomains(c, item['url'] as String?, except: service);
    app['fqdn'] = '${item['url'] ?? ''}'.isEmpty ? null : item['url'];
  }
}

List<String> _domains(Row service) => [for (final app in subApps(service)) ?app['fqdn'] as String?]..sort();

Object? _create(Ctx c) {
  c.requireInstantDeploy();
  c.requireJson();
  final rules = {
    ..._rules,
    'type': 'string|required_without:docker_compose_raw',
    'docker_compose_raw': 'string|required_without:type',
    'project_uuid': 'string|required',
    'environment_name': 'string|nullable',
    'environment_uuid': 'string|nullable',
    'server_uuid': 'string|required',
    'destination_uuid': 'string|nullable',
    'tags': 'array|nullable',
  };
  validate(c.body, rules, allowed: rules.keys, plainMessages: true);
  if (c.filled('type') && c.filled('docker_compose_raw')) {
    c.fail(422, 'You cannot provide both service type and docker_compose_raw. Use one or the other.');
  }
  final (:environment, :destination) = findPlace(c);
  final type = c.filled('type') ? '${c.body['type']}' : null;
  if (type != null && !_templates.containsKey(type)) {
    throw ApiError(404, {'message': 'Service not found.', 'valid_service_types': _templates.keys.toList()});
  }
  final compose = type == null ? _decodeCompose(c) : "services:\n  $type:\n    image: '${_templates[type]}'\n";
  final service = newService(
    c.store,
    name: '',
    description: c.body['description'] as String?,
    environment: environment,
    destination: destination,
    type: type,
    compose: compose,
  );
  service['name'] = c.body['name'] ?? '${type ?? 'service'}-${service['uuid']}';
  for (final flag in _flags) {
    if (c.has(flag)) service[flag] = c.body[flag];
  }
  _parse(c.store, service, compose);
  if (type != null) {
    subApps(service).first['fqdn'] = 'https://$type-${service['uuid']}.apps.example.com';
  }
  _applyUrls(c, service);
  c.store.services.add(service);
  attachTags(c, service, c.body['tags'] as List<Object?>? ?? const []);
  if (c.boolean('instant_deploy')) startLater(c.store, partsOf(service));
  c.audit('api.service.created', type: 'service', resource: service);
  return c.json({'uuid': service['uuid'], 'domains': _domains(service)}, 201);
}

Object? _update(Ctx c) {
  c.requireJson();
  final service = findService(c);
  c.requireInstantDeploy();
  const rules = {..._rules, 'include_coolify_default_variables': 'boolean'};
  validate(c.body, rules, allowed: rules.keys, plainMessages: true);
  final compose = c.has('docker_compose_raw') ? _decodeCompose(c) : null;
  for (final field in ['name', 'description', ..._flags]) {
    if (c.has(field)) service[field] = c.body[field];
  }
  if (compose != null) {
    service['docker_compose_raw'] = compose;
    service['docker_compose'] = compose;
    _parse(c.store, service, compose);
  }
  _applyUrls(c, service);
  c.store.touch(service);
  if (c.boolean('instant_deploy')) startLater(c.store, partsOf(service));
  c.audit('api.service.updated', type: 'service', resource: service);
  return {'uuid': service['uuid'], 'domains': _domains(service)};
}

const _applicationRules = {
  'url': 'nullable|string',
  'noindex_domains': 'array|nullable',
  'human_name': 'nullable|string|max:255',
  'description': 'nullable|string',
  'image': 'nullable|string',
  'exclude_from_status': 'boolean',
  'is_log_drain_enabled': 'boolean',
  'is_gzip_enabled': 'boolean',
  'traefik_certificate_resolver': 'nullable|string|max:255',
  'is_stripprefix_enabled': 'boolean',
  'is_force_https_enabled': 'boolean',
  'is_permanent_redirect_enabled': 'boolean',
  'redirect': 'in:www,non-www,both',
  'max_restart_count': 'integer|min:0',
};
const _databaseRules = {
  'human_name': 'nullable|string|max:255',
  'description': 'nullable|string',
  'image': 'string',
  'exclude_from_status': 'boolean',
  'is_log_drain_enabled': 'boolean',
  'is_public': 'boolean',
  'public_port': 'nullable|integer|min:1|max:65535',
  'public_port_timeout': 'nullable|integer|min:1',
};

/// The containers of a service, as `applications` and `databases`.
void _parts(Api api, {required bool application}) {
  final kind = application ? 'application' : 'database';
  final param = application ? 'app_uuid' : 'database_uuid';
  final list = '/services/{uuid}/${kind}s';
  final one = '$list/{$param}';
  List<Row> partsIn(Row service) => application ? subApps(service) : subDatabases(service);
  // Only the databases also hide the id of their service.
  Row json(Row part) => clean(part, hide: ['id', if (!application) 'service_id']);
  (Row, Row) find(Ctx c) {
    final service = findService(c);
    return (service, c.store.find(partsIn(service), c.p(param)) ?? c.fail(404, 'Service $kind not found.'));
  }

  Row ready(Ctx c) {
    final (service, part) = find(c);
    if (!c.store.isFunctional(c.store.serverOf(service))) {
      c.fail(400, 'Server is not functional.');
    }
    return part;
  }

  api.get(list, (c) => [...partsIn(findService(c)).map(json)]);
  api.get(one, (c) => json(find(c).$2));
  api.patch(one, (c) {
    c.requireJson();
    final (service, part) = find(c);
    final rules = application ? _applicationRules : _databaseRules;
    validate(c.body, rules, allowed: rules.keys, plainMessages: true);
    if (!application) _checkPublic(c, service, part);
    if (c.has('url')) {
      checkDomains(c, c.body['url'] as String?, except: service);
      part['fqdn'] = c.body['url'];
    }
    for (final field in rules.keys) {
      if (field != 'url' && c.has(field)) part[field] = c.body[field];
    }
    c.store.touch(part);
    c.audit('api.service_$kind.updated', type: 'service', resource: service);
    return json(part);
  });
  Object? logs(Ctx c) {
    final part = ready(c);
    if (!_running(part)) {
      c.fail(400, 'Service $kind container is not running.');
    }
    return containerLogs(c, part);
  }

  api.get('$one/logs', logs);
  if (application) api.post('$one/logs', logs);
  Object? Function(Ctx c) action(String name, void Function(Store store, Row part) run) => (c) {
    run(c.store, ready(c));
    c.audit('api.service_$kind.$name', type: 'service', resource: findService(c));
    return {'message': 'Service $kind $name request queued.'};
  };
  api.post('$one/start', action('deploy', (store, part) => startLater(store, [part])));
  api.post('$one/restart', action('restart', (store, part) => startLater(store, [part], restart: true)));
  api.post('$one/stop', action('stop', (store, part) => stopLater(store, [part])));
}

void _checkPublic(Ctx c, Row service, Row part) {
  if (c.has('is_public') && c.body['is_public'] != part['is_public']) {
    c.requireDeploy(
      'Making a database public or private starts or stops its proxy on the server, so it needs a token with the deploy permission.',
    );
  }
  final public = c.boolean('is_public', part['is_public'] == true);
  final port = c.has('public_port') ? c.body['public_port'] : part['public_port'];
  if ((c.has('is_public') || c.has('public_port')) && public && port == null) {
    throw ApiError.invalid({
      'public_port': ['A public port is required when the database is public.'],
    });
  }
  final server = c.store.serverOf(service);
  final others = [
    for (final row in c.store.databases)
      if (c.store.serverOf(row) == server) row,
    for (final row in c.store.services)
      if (c.store.serverOf(row) == server) ...subDatabases(row),
  ];
  if (public && others.any((row) => row != part && row['is_public'] == true && '${row['public_port']}' == '$port')) {
    c.fail(400, 'Public port already used by another database.');
  }
  if (c.boolean('is_log_drain_enabled')) {
    throw ApiError.invalid({
      'is_log_drain_enabled': ['Log drain is not enabled on the server for this service.'],
    });
  }
}
