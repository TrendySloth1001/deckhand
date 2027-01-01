import '../core/api.dart';
import '../core/serialize.dart';
import '../core/store.dart';
import '../core/validate.dart';
import '../data/factories.dart';
import 'lookup.dart';
import 'server_settings.dart';
import 'server_transfer.dart';

void registerServers(Api api) {
  api.get(
    '/servers',
    (c) => [
      for (final server in c.store.servers)
        {
          for (final key in ['uuid', 'name', 'description', 'ip', 'port', 'user']) key: server[key],
          for (final key in ['is_reachable', 'is_usable']) key: (server['settings']! as Row)[key],
          'settings': serverSettings(c, server),
        },
    ],
  );
  api.get('/servers/{uuid}', (c) {
    final server = findServer(c);
    return {...serverJson(c, server), if (c.q('resources') != null) 'resources': _resources(c, server)};
  });
  api.get('/servers/{uuid}/resources', (c) => _resources(c, findServer(c)));
  api.get('/servers/{uuid}/domains', _domains);
  api.post('/servers', _create);
  api.patch('/servers/{uuid}', _update);
  api.delete('/servers/{uuid}', _delete);
  api.post('/servers/{uuid}/validate', (c) {
    final server = findServer(c);
    validate(c.body, {'install': 'boolean'});
    final install = c.boolean('install');
    if (install) {
      c.requireDeploy(
        'Installing the server runs commands on it and starts the proxy, so it needs a token with the deploy permission.',
      );
    }
    validateLater(c.store, server);
    c.audit('api.server.validated', type: 'server', resource: server);
    return c.json({'message': install ? 'Validation and installation started.' : 'Validation started.'}, 201);
  });
  api.post('/servers/{uuid}/host-key/reset', (c) {
    final server = findServer(c);
    validate(c.body, {'ssh_host_key': 'string|nullable|max:16384'});
    final key = c.filled('ssh_host_key') ? '${c.body['ssh_host_key']}' : null;
    if (key != null) _checkHostKey(key);
    final fingerprints = [if (key != null) 'SHA256:FAKEfingerprintofnewkey'];
    (server['settings']! as Row).addAll({
      'ssh_host_key': key,
      'ssh_host_key_source': key == null ? null : 'manual',
      'ssh_host_key_trusted_at': key == null ? null : c.store.now,
      'ssh_host_key_pending': null,
      'ssh_host_key_fingerprints': fingerprints,
      'ssh_host_key_pending_fingerprints': <String>[],
    });
    c.audit('api.server.host_key_reset', type: 'server', resource: server);
    return {'message': 'Host key reset.', 'ssh_host_key_fingerprints': fingerprints};
  });
  registerServerSettings(api);
  registerServerTransfer(api);
}

List<Row> _resources(Ctx c, Row server) => [
  for (final row in resourcesOfServer(c.store, server))
    {
      'id': row['id'],
      'uuid': row['uuid'],
      'name': row['name'],
      'type': typeOf(row),
      'created_at': row['created_at'],
      'updated_at': row['updated_at'],
      'status': statusOf(row),
    },
];

Object? _domains(Ctx c) {
  final server = findServer(c);
  final uuid = c.q('uuid');
  if (uuid != null) {
    final app = c.store.find(c.store.applications, uuid) ?? c.fail(404, 'Application not found.');
    final fqdn = app['fqdn'] as String?;
    return fqdn == null ? <String>[] : fqdn.split(',');
  }
  final here = resourcesOfServer(c.store, server).where((row) => !row.containsKey('database_type')).toList();
  if (here.isEmpty) return <Row>[];
  return [
    {
      'ip': server['ip'],
      'domains': [for (final row in here) ...hostsOf(row)],
    },
  ];
}

/// Checks a server and writes what Coolify found. Only the made-up offline address
/// (198.51.100.24) does not answer.
void validateLater(Store store, Row server) => store.after(const Duration(seconds: 3), () {
  final works = server['ip'] != '198.51.100.24';
  (server['settings']! as Row).addAll({
    'is_reachable': works,
    'is_usable': works,
    if (works) ...{'docker_version': '28.3.2', 'docker_version_checked_at': store.now},
  });
  server['validation_logs'] = works
      ? null
      : 'ssh: connect to host ${server['ip']} port ${server['port']}: Connection timed out';
  (server['proxy']! as Row)['status'] = works ? 'running' : 'exited';
  store.touch(server);
});

void _checkHostKey(String key) {
  if (!RegExp(r'(ssh|ecdsa)-\S+ \S+').hasMatch(key)) {
    throw ApiError.invalid({
      'ssh_host_key': ['The SSH host key must contain public key lines ("type base64") or known_hosts lines.'],
    });
  }
}

const _rules = {
  'name': 'string|min:3|max:255|name',
  'description': 'string|nullable',
  'port': 'integer|nullable|min:1|max:65535',
  'user': 'string|nullable',
  'server_role': 'string|nullable|in:deployment,build,both',
  'is_build_server': 'boolean|nullable',
  'instant_validate': 'boolean|nullable',
  'proxy_type': 'string|nullable',
};
const _advanced = {
  'concurrent_builds': 'integer|min:1',
  'dynamic_timeout': 'integer|min:1',
  'deployment_queue_limit': 'integer|min:1',
  'server_disk_usage_notification_threshold': 'integer|min:1|max:100',
  'server_disk_usage_check_frequency': 'string|cron',
  'server_disk_usage_notification_interval_hours': 'integer|min:1|max:720',
  'connection_timeout': 'integer|min:1|max:300',
  'is_terminal_enabled': 'boolean|nullable',
  'wildcard_domain': 'nullable|url',
  'public_ipv4': 'nullable|string',
  'public_ipv6': 'nullable|string',
  'server_timezone': 'string',
  'backup_compression_cpu_percentage': 'integer|in:25,50,75,100',
};
const proxyTypes = ['none', 'traefik', 'nginx', 'caddy'];

/// The role of the request; `is_build_server` is the old name of one of them.
String? _role(Ctx c) {
  if (c.filled('is_build_server') &&
      c.filled('server_role') &&
      c.boolean('is_build_server') != (c.body['server_role'] == 'build')) {
    throw ApiError.invalid({
      'is_build_server': ['is_build_server is deprecated and conflicts with server_role. Send only server_role.'],
    });
  }
  if (c.filled('server_role')) return '${c.body['server_role']}';
  if (!c.filled('is_build_server')) return null;
  return c.boolean('is_build_server') ? 'build' : 'both';
}

void _checkProxyType(Ctx c) {
  if (c.filled('proxy_type') && !proxyTypes.contains('${c.body['proxy_type']}'.toLowerCase())) {
    c.fail(422, 'Invalid proxy type.');
  }
}

Row _key(Ctx c) =>
    c.store.find(c.store.keys, c.body['private_key_uuid'] as String?) ?? c.fail(404, 'Private key not found.');

void _checkEndpoint(Ctx c, Object? ip, int port, {Row? except}) {
  if (c.store.servers.any((row) => row != except && row['ip'] == ip && row['port'] == port)) {
    c.fail(400, 'A server with this IP/Domain and SSH port is already in use.');
  }
}

int? _port(Ctx c) => c.filled('port') ? int.parse('${c.body['port']}') : null;

/// Adds a server with the destination that every server gets.
Row addServer(Store store, Row server) {
  store.servers.add(server);
  store.destinations.add(newDestination(store, server));
  return server;
}

Object? _create(Ctx c) {
  c.requireJson();
  final rules = {
    ..._rules,
    'ip': 'string|required',
    'private_key_uuid': 'string|required',
    'ssh_host_key': 'string|nullable|max:16384',
  };
  validate(c.body, rules, allowed: rules.keys);
  final hostKey = c.filled('ssh_host_key') ? '${c.body['ssh_host_key']}' : null;
  if (hostKey != null) _checkHostKey(hostKey);
  final role = _role(c) ?? 'both';
  _checkProxyType(c);
  final key = _key(c);
  final port = _port(c) ?? 22;
  _checkEndpoint(c, c.body['ip'], port);
  final server = newServer(
    c.store,
    name: c.filled('name') ? '${c.body['name']}' : 'quiet-example-server',
    description: c.body['description'] as String?,
    ip: '${c.body['ip']}',
    port: port,
    user: c.filled('user') ? '${c.body['user']}' : 'root',
    privateKeyId: key['id'],
    role: role,
    reachable: false,
    settings: {'ssh_host_key': ?hostKey},
  );
  server.addAll({
    'unreachable_notification_sent': false,
    'unreachable_count': 0,
    'validation_logs': null,
    'sentinel_updated_at': null,
  });
  if (c.filled('proxy_type')) {
    (server['proxy']! as Row)['type'] = '${c.body['proxy_type']}'.toUpperCase();
  }
  addServer(c.store, server);
  if (c.boolean('instant_validate')) validateLater(c.store, server);
  c.audit('api.server.created', type: 'server', resource: server);
  return c.json({'uuid': server['uuid']}, 201);
}

Object? _update(Ctx c) {
  c.requireJson();
  final rules = {..._rules, 'ip': 'string|nullable', 'private_key_uuid': 'string|nullable', ..._advanced};
  validate(c.body, rules, allowed: rules.keys);
  final server = findServer(c);
  final settings = server['settings']! as Row;
  _checkEndpoint(c, c.filled('ip') ? c.body['ip'] : server['ip'], _port(c) ?? server['port']! as int, except: server);
  _checkProxyType(c);
  final key = c.filled('private_key_uuid') ? _key(c) : null;
  final role = _role(c);
  if (role == 'build' && settings['server_role'] != 'build' && resourcesOfServer(c.store, server).isNotEmpty) {
    throw ApiError.invalid({
      'server_role': ['A server with existing resources cannot be configured as build only.'],
    });
  }
  final proxy = server['proxy']! as Row;
  final type = '${c.body['proxy_type'] ?? ''}'.toUpperCase();
  if (type.isNotEmpty && type != proxy['type']) {
    c.requireDeploy(
      'Changing the proxy type starts the new proxy on the server, so it needs a token with the deploy permission.',
    );
    proxy['type'] = type;
  }
  for (final field in ['name', 'description', 'ip', 'user']) {
    if (c.has(field)) server[field] = c.body[field];
  }
  server['port'] = _port(c) ?? server['port'];
  if (key != null) server['private_key_id'] = key['id'];
  if (role != null) {
    settings['server_role'] = role;
    settings['is_build_server'] = role == 'build';
  }
  for (final field in _advanced.keys) {
    // The server that Coolify runs on takes these from Coolify's own settings, and nobody is told.
    if (field.startsWith('public_') && server['ip'] == 'host.docker.internal') continue;
    final clearable = field == 'wildcard_domain' || field.startsWith('public_');
    if (c.has(field) && (clearable || c.body[field] != null)) {
      settings[field] = c.body[field];
    }
  }
  c.store.touch(server);
  if (c.boolean('instant_validate')) validateLater(c.store, server);
  c.audit('api.server.updated', type: 'server', resource: server);
  return c.json({'uuid': server['uuid']}, 201);
}

Object? _delete(Ctx c) {
  final server = findServer(c);
  bool flag(String name, {bool fallback = false}) {
    final value = c.q(name);
    if (value == null) return fallback;
    if (const {'1', 'true', 'on', 'yes'}.contains(value)) return true;
    if (const {'0', 'false', 'off', 'no'}.contains(value)) return false;
    c.fail(422, '$name must be a boolean.');
  }

  final force = c.boolean('force');
  final fromProvider = flag('delete_from_provider');
  final removeKey = flag('remove_ssh_key');
  flag('remove_resources_from_server', fallback: true);
  final resources = resourcesOfServer(c.store, server);
  final transfer = server['_transfer'];
  if (transfer is Map && transfer['status'] == 'transferred') {
    if (fromProvider || removeKey) {
      c.fail(
        422,
        'This server is managed by another Coolify instance. Delete its cloud server or SSH key from that instance.',
      );
    }
  } else if (resources.isNotEmpty && !force) {
    c.fail(
      400,
      'Server has resources. Use ?force=true to delete all resources and the server, or delete resources manually first.',
    );
  }
  if (fromProvider &&
      ['hetzner_server_id', 'vultr_instance_id', 'digitalocean_droplet_id'].every((field) => server[field] == null)) {
    c.fail(422, 'Server is not linked to a cloud provider.');
  }
  if (force || fromProvider) {
    c.requireDeploy('Deleting the resources or the cloud server needs a token with the deploy permission.');
  }
  if (removeKey && !fromProvider) {
    if (resources.isNotEmpty) {
      c.fail(422, 'Delete the resources of the server first, then delete the server with remove_ssh_key.');
    }
    if (!c.store.isFunctional(server)) {
      c.fail(
        422,
        'The server is not reachable, so the SSH key cannot be removed from it. Delete the server without remove_ssh_key.',
      );
    }
  }
  for (final row in resources) {
    removeResource(c.store, row);
  }
  for (final app in c.store.applications) {
    (app['_additional']! as List<Row>).removeWhere((row) => row['server_id'] == server['id']);
  }
  c.store.destinations.removeWhere((row) => row['server_id'] == server['id']);
  c.store.servers.remove(server);
  c.audit('api.server.deleted', type: 'server', resource: server);
  return {'message': 'Server deleted.'};
}
