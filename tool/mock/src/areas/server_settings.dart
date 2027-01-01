import 'dart:convert';

import '../core/api.dart';
import '../core/store.dart';
import '../core/validate.dart';
import '../data/factories.dart';
import 'lookup.dart';
import 'servers.dart';

/// The pages of a server: cleanup, log drains, Sentinel, image scanning, tunnel, proxy,
/// registries and destinations.
void registerServerSettings(Api api) {
  _cleanup(api);
  _section(
    api,
    'log-drains',
    rules: _drainRules,
    secrets: const [
      'logdrain_newrelic_license_key',
      'logdrain_axiom_api_key',
      'logdrain_custom_config',
      'logdrain_custom_config_parser',
    ],
    check: _checkDrains,
  );
  _section(
    api,
    'sentinel',
    rules: _sentinelRules,
    secrets: const ['sentinel_token', 'sentinel_custom_url', 'geoip_maxmind_license_key'],
    extra: (server) => {
      'is_sentinel_enabled': (server['settings']! as Row)['is_sentinel_enabled'],
      'sentinel_updated_at': server['sentinel_updated_at'],
    },
  );
  _section(
    api,
    'image-scanning',
    rules: _scanRules,
    extra: (server) {
      final on = (server['settings']! as Row)['is_image_scan_enabled'] == true;
      return {
        'scanner_state': on ? 'ready' : null,
        'scanner_failed_step': null,
        'scanner_built_at': on ? isoStamp(DateTime.now().subtract(const Duration(days: 5))) : null,
        'scanner_disk_used_bytes': on ? 734003200 : null,
      };
    },
    check: (c, settings) {
      if (c.body.isEmpty) {
        throw ApiError.invalid({
          'is_image_scan_enabled': ['This field is required.'],
        });
      }
    },
  );
  _tunnel(api);
  _proxy(api);
  _registries(api);
  _destinations(api);
}

const _cleanupRules = {
  'docker_cleanup_frequency': 'string|cron',
  'docker_cleanup_threshold': 'integer|min:1|max:99',
  'force_docker_cleanup': 'boolean',
  'delete_unused_volumes': 'boolean',
  'delete_unused_networks': 'boolean',
  'disable_application_image_retention': 'boolean',
};
const _drainRules = {
  'is_logdrain_newrelic_enabled': 'boolean',
  'logdrain_newrelic_license_key': 'nullable|string',
  'logdrain_newrelic_base_uri': 'nullable|url',
  'is_logdrain_axiom_enabled': 'boolean',
  'logdrain_axiom_dataset_name': 'nullable|string',
  'logdrain_axiom_api_key': 'nullable|string',
  'logdrain_axiom_domain': 'nullable|string',
  'is_logdrain_custom_enabled': 'boolean',
  'logdrain_custom_config': 'nullable|string',
  'logdrain_custom_config_parser': 'nullable|string',
  'is_logdrain_cloudwatch_enabled': 'boolean',
  'logdrain_cloudwatch_region': 'nullable|string|max:64',
  'logdrain_cloudwatch_group': 'nullable|string',
  'logdrain_cloudwatch_stream_prefix': 'nullable|string|max:256',
};
const _sentinelRules = {
  'is_metrics_enabled': 'boolean',
  'is_sentinel_debug_enabled': 'boolean',
  'sentinel_token': 'string|max:500',
  'sentinel_metrics_refresh_rate_seconds': 'integer|min:1',
  'sentinel_metrics_history_days': 'integer|min:1',
  'sentinel_push_interval_seconds': 'integer|min:10',
  'sentinel_custom_url': 'nullable|url',
  'traffic_topn': 'integer|min:1|max:1000',
  'traffic_sample_threshold': 'integer|min:0',
  'traffic_retention_1h_days': 'integer|min:1|max:365',
  'traffic_retention_1d_days': 'integer|min:1|max:3650',
  'is_geoip_enabled': 'boolean',
  'geoip_refresh_days': 'integer|min:1',
  'geoip_maxmind_license_key': 'nullable|string|max:255',
  'traffic_ip_mode': 'string|in:full,anonymized,off',
};
const _scanRules = {
  'is_image_scan_enabled': 'boolean',
  'image_scan_memory_mb': 'integer|in:1024,2048,4096,8192',
  'image_scan_syft_timeout': 'integer|in:300,600,1200,1800,3600',
  'image_scan_grype_timeout': 'integer|in:300,600,1200,1800,3600',
  'image_scan_cpus': 'numeric|in:0.5,1,2,4',
};

/// A GET and a PATCH on some columns of the server settings.
void _section(
  Api api,
  String name, {
  required Map<String, String> rules,
  List<String> secrets = const [],
  Row Function(Row server)? extra,
  void Function(Ctx c, Row settings)? check,
}) {
  Row json(Ctx c, Row server) => {
    for (final field in rules.keys)
      if (c.sensitive || !secrets.contains(field)) field: (server['settings']! as Row)[field],
    ...?extra?.call(server),
  };
  api.get('/servers/{uuid}/$name', (c) => json(c, findServer(c)));
  api.patch('/servers/{uuid}/$name', (c) {
    c.requireJson();
    final server = findServer(c);
    validate(c.body, rules, allowed: rules.keys);
    final settings = server['settings']! as Row;
    check?.call(c, {...settings, ...c.body});
    settings.addAll(c.body);
    c.audit('api.server.${name.replaceAll('-', '_')}_updated', type: 'server', resource: server);
    return json(c, server);
  });
}

void _checkDrains(Ctx c, Row settings) {
  final errors = <String, Object?>{};
  void need(String switchName, Map<String, String> fields) {
    if (settings['is_logdrain_${switchName}_enabled'] != true) return;
    fields.forEach((field, message) {
      if ('${settings[field] ?? ''}'.trim().isEmpty) errors[field] = [message];
    });
  }

  need('newrelic', {
    'logdrain_newrelic_license_key': 'The New Relic license key is required when New Relic log drain is enabled.',
    'logdrain_newrelic_base_uri': 'The New Relic base URI is required when New Relic log drain is enabled.',
  });
  need('axiom', {
    'logdrain_axiom_dataset_name': 'The Axiom dataset name is required when Axiom log drain is enabled.',
    'logdrain_axiom_api_key': 'The Axiom API key is required when Axiom log drain is enabled.',
  });
  need('custom', {
    'logdrain_custom_config': 'The custom log drain config is required when custom log drain is enabled.',
  });
  if (settings['is_logdrain_cloudwatch_enabled'] == true &&
      ['newrelic', 'axiom', 'custom'].any((name) => settings['is_logdrain_${name}_enabled'] == true)) {
    errors['is_logdrain_cloudwatch_enabled'] = [
      'Amazon CloudWatch Logs cannot be enabled together with another log drain.',
    ];
  }
  need('cloudwatch', {
    'logdrain_cloudwatch_region': 'The CloudWatch region is required when Amazon CloudWatch Logs is enabled.',
    'logdrain_cloudwatch_group': 'The CloudWatch log group is required when Amazon CloudWatch Logs is enabled.',
  });
  if (errors.isNotEmpty) throw ApiError.invalid(errors);
}

void _cleanup(Api api) {
  _section(
    api,
    'docker-cleanup',
    rules: _cleanupRules,
    check: (c, settings) {
      if (c.boolean('delete_unused_volumes')) {
        c.requireDeploy(
          'Deleting unused volumes removes data on the server, so it needs a token with the deploy permission.',
        );
      }
    },
  );
  api.post('/servers/{uuid}/docker-cleanup/run', (c) {
    final server = findServer(c);
    const rules = {'delete_unused_volumes': 'boolean', 'delete_unused_networks': 'boolean'};
    validate(c.body, rules, allowed: rules.keys);
    final run = <String, Object?>{
      'uuid': c.store.newUuid(),
      'status': 'running',
      'message': null,
      'finished_at': null,
      'created_at': c.store.now,
      'updated_at': c.store.now,
    };
    (server['_cleanups']! as List<Row>).insert(0, run);
    c.store.after(const Duration(seconds: 4), () {
      final works = c.store.isFunctional(server);
      run.addAll({
        'status': works ? 'success' : 'failed',
        'message': works
            ? '[{"command":"docker image prune -af","output":"Total reclaimed space: 412MB"}]'
            : 'Server is not functional.',
        'finished_at': c.store.now,
        'updated_at': c.store.now,
      });
    });
    c.audit('api.server.docker_cleanup_run', type: 'server', resource: server);
    return {'message': 'Manual cleanup job started. Depending on the amount of data, this might take a while.'};
  });
  api.get(
    '/servers/{uuid}/docker-cleanup/executions',
    (c) => (findServer(c)['_cleanups']! as List<Row>).take(20).toList(),
  );
}

void _tunnel(Api api) {
  Row json(Row server) => {
    'is_cloudflare_tunnel': (server['settings']! as Row)['is_cloudflare_tunnel'],
    'ip': server['ip'],
    'ip_previous': server['ip_previous'],
  };
  void set(Row server, bool on) {
    (server['settings']! as Row)['is_cloudflare_tunnel'] = on;
    if (!on && server['ip_previous'] != null) {
      server['ip'] = server['ip_previous'];
    }
  }

  const path = '/servers/{uuid}/cloudflare-tunnel';
  api.get(path, (c) => json(findServer(c)));
  api.patch(path, (c) {
    c.requireJson();
    final server = findServer(c);
    const rules = {'is_cloudflare_tunnel': 'required|boolean'};
    validate(c.body, rules, allowed: rules.keys);
    set(server, c.boolean('is_cloudflare_tunnel'));
    return json(server);
  });
  api.post('$path/enable', (c) {
    final server = findServer(c);
    set(server, true);
    return {'message': 'Cloudflare Tunnel enabled.', ...json(server)};
  });
  api.post('$path/disable', (c) {
    final server = findServer(c);
    set(server, false);
    return {
      'message':
          'Cloudflare Tunnel disabled.${server['ip_previous'] != null ? ' Server IP restored to its previous IP address.' : ' Action required: Update the server IP address to its real IP address if needed.'}',
      ...json(server),
    };
  });
}

void _requireFunctional(Ctx c, Row server) {
  if (!c.store.isFunctional(server)) c.fail(400, 'Server is not functional.');
}

void _proxy(Api api) {
  Row json(Ctx c, Row server) {
    final proxy = server['proxy']! as Row;
    final settings = server['settings']! as Row;
    return {
      'proxy_type': proxy['type'],
      'status': proxy['status'],
      'redirect_enabled': proxy['redirect_enabled'] ?? true,
      'redirect_url': proxy['redirect_url'],
      'proxy_error_page': server['proxy_error_page'],
      'generate_exact_labels': settings['generate_exact_labels'],
      'traefik_certificate_resolver': settings['traefik_certificate_resolver'] ?? 'letsencrypt',
      if (c.sensitive) 'configuration': proxy['last_saved_proxy_configuration'],
    };
  }

  const path = '/servers/{uuid}/proxy';
  api.get(path, (c) => json(c, findServer(c)));
  api.patch(path, (c) {
    c.requireJson();
    const rules = {
      'redirect_enabled': 'boolean',
      'redirect_url': 'nullable|url',
      'proxy_error_page': 'nullable|string',
      'generate_exact_labels': 'boolean',
      'traefik_certificate_resolver': 'nullable|string|max:255',
      'proxy_type': 'string|nullable',
    };
    validate(c.body, rules, allowed: rules.keys);
    final server = findServer(c);
    final proxy = server['proxy']! as Row;
    final settings = server['settings']! as Row;
    final type = '${c.body['proxy_type'] ?? ''}'.toUpperCase();
    if (type.isNotEmpty && !proxyTypes.contains(type.toLowerCase())) {
      throw ApiError.invalid({
        'proxy_type': ['Invalid proxy type.'],
      });
    }
    if (type.isNotEmpty && type != proxy['type']) {
      c.requireDeploy(
        'Changing the proxy type starts the new proxy on the server, so it needs a token with the deploy permission.',
      );
      proxy['type'] = type;
    }
    if (const ['redirect_enabled', 'redirect_url', 'proxy_error_page', 'traefik_certificate_resolver'].any(c.has)) {
      c.requireDeploy(
        'Coolify applies the redirect, the error page, and the certificate resolver on the server at once, so they need a token with the deploy permission.',
      );
    }
    for (final field in ['redirect_enabled', 'redirect_url']) {
      if (c.has(field)) proxy[field] = c.body[field];
    }
    if (c.has('proxy_error_page')) {
      server['proxy_error_page'] = c.body['proxy_error_page'];
    }
    for (final field in ['generate_exact_labels', 'traefik_certificate_resolver']) {
      if (c.has(field)) settings[field] = c.body[field];
    }
    c.audit('api.proxy.updated', type: 'server', resource: server);
    return json(c, server);
  });
  api.put('$path/configuration', (c) {
    c.requireDeploy(
      'Coolify applies the proxy configuration on the server, so it needs a token with the deploy permission.',
    );
    c.requireJson();
    const rules = {'configuration': 'required|string'};
    validate(c.body, rules, allowed: rules.keys);
    final server = findServer(c);
    var text = '${c.body['configuration']}';
    try {
      text = utf8.decode(base64.decode(text));
    } on FormatException {
      // Plain text is fine as well.
    }
    _requireFunctional(c, server);
    (server['proxy']! as Row)['last_saved_proxy_configuration'] = text;
    c.audit('api.proxy.configuration_saved', type: 'server', resource: server);
    return {...json(c, server), 'message': 'Proxy configuration saved.'};
  });
  api.post('$path/restart', (c) {
    final server = findServer(c);
    _requireFunctional(c, server);
    final proxy = server['proxy']! as Row;
    c.store.after(const Duration(milliseconds: 500), () => proxy['status'] = 'restarting');
    c.store.after(const Duration(seconds: 4), () => proxy['status'] = 'running');
    c.audit('api.proxy.restarted', type: 'server', resource: server);
    return {'message': 'Proxy restart queued.'};
  });
}

void _registries(Api api) {
  const path = '/servers/{uuid}/registries';
  List<Row> listOf(Row server) => server['_registries']! as List<Row>;
  void requireReachable(Ctx c, Row server) {
    if (!c.store.isFunctional(server)) {
      c.fail(400, 'The server is not reachable. Validate the server first.');
    }
  }

  String host(String registry) {
    final name = registry.replaceFirst(RegExp('^https?://'), '').split('/').first.toLowerCase();
    if (!RegExp(r'^[a-z0-9.-]+(:\d+)?$').hasMatch(name)) {
      throw ApiError.invalid({
        'registry': ['Enter a registry host, for example ghcr.io or registry.example.com:5000.'],
      });
    }
    return name;
  }

  Row? find(Row server, String name) => listOf(server).where((row) => row['registry'] == name).firstOrNull;

  api.get(path, (c) {
    final server = findServer(c);
    return {
      'registries': listOf(server),
      'error': c.store.isFunctional(server)
          ? null
          : 'The server is not reachable. Validate the server to read its registry logins.',
    };
  });
  api.post(path, (c) {
    c.requireJson();
    const rules = {
      'registry': 'required|string|max:255',
      'username': 'required|string|max:255',
      'password': 'required|string|max:20000',
    };
    validate(c.body, rules, allowed: rules.keys);
    final name = host('${c.body['registry']}');
    final server = findServer(c);
    requireReachable(c, server);
    final row = find(server, name) ?? {'registry': name, 'used_by': <Row>[]};
    if (find(server, name) == null) listOf(server).add(row);
    row.addAll({'logged_in': true, 'source': 'auths', 'username': c.body['username']});
    c.audit('api.docker_registry.login', type: 'server', resource: server);
    return {'message': 'Logged in to $name.'};
  });
  api.post('$path/{registry}/check', (c) {
    final name = host(c.p('registry'));
    final server = findServer(c);
    requireReachable(c, server);
    if (find(server, name)?['logged_in'] != true) {
      c.fail(400, 'Login check failed: not logged in to $name.');
    }
    return {'message': 'The login for $name works.'};
  });
  api.delete('$path/{registry}', (c) {
    final name = host(c.p('registry'));
    final server = findServer(c);
    requireReachable(c, server);
    final row = find(server, name);
    row?.addAll({'logged_in': false, 'source': null, 'username': null});
    if (row != null && (row['used_by']! as List).isEmpty) {
      listOf(server).remove(row);
    }
    c.audit('api.docker_registry.logout', type: 'server', resource: server);
    return {'message': 'Logged out from $name.'};
  });
}

void _destinations(Api api) {
  Row json(Store store, Row row) => {
    'uuid': row['uuid'],
    'name': row['name'],
    'network': row['network'],
    'type': 'standalone',
    'server_uuid': store.byId(store.servers, row['server_id'])?['uuid'],
    'created_at': row['created_at'],
    'updated_at': row['updated_at'],
  };
  // These come from Laravel's firstOrFail(), so the text is not Coolify's.
  Row find(Ctx c) =>
      c.store.find(c.store.destinations, c.p('uuid')) ??
      c.fail(404, r'No query results for model [App\Models\SwarmDocker].');
  Row server(Ctx c) =>
      c.store.find(c.store.servers, c.p('server_uuid')) ??
      c.fail(404, r'No query results for model [App\Models\Server].');

  api.get('/destinations', (c) => [for (final row in c.store.destinations) json(c.store, row)]);
  api.get('/destinations/{uuid}', (c) => json(c.store, find(c)));
  api.get('/servers/{server_uuid}/destinations', (c) {
    final id = server(c)['id'];
    return [
      for (final row in c.store.destinations)
        if (row['server_id'] == id) json(c.store, row),
    ];
  });
  api.post('/servers/{server_uuid}/destinations', (c) {
    c.requireJson();
    final target = server(c);
    const rules = {
      'name': 'nullable|string|max:255',
      'network': 'required|string|max:255',
      'type': 'nullable|in:standalone,swarm',
    };
    validate(c.body, rules, allowed: rules.keys);
    final network = '${c.body['network']}';
    if (const {'bridge', 'host', 'none'}.contains(network.toLowerCase())) {
      throw ApiError.invalid({
        'network': ['The network name is reserved by Docker. Use a different name.'],
      });
    }
    if (c.body['type'] == 'swarm') {
      c.fail(422, 'Destination type must be standalone for this server.');
    }
    if (c.store.destinations.any((row) => row['server_id'] == target['id'] && row['network'] == network)) {
      c.fail(409, 'A destination with this network already exists on the server.');
    }
    _requireFunctional(c, target);
    final row = newDestination(
      c.store,
      target,
      name: c.filled('name') ? '${c.body['name']}' : '${target['name']}-$network',
      network: network,
    );
    c.store.destinations.add(row);
    return c.json(json(c.store, row), 201);
  });
  api.patch('/destinations/{uuid}', (c) {
    c.requireJson();
    const rules = {'name': 'required|string|max:255'};
    validate(c.body, rules, allowed: rules.keys);
    final row = find(c);
    row['name'] = c.body['name'];
    c.store.touch(row);
    return json(c.store, row);
  });
  api.delete('/destinations/{uuid}', (c) {
    final row = find(c);
    if (c.store.resources.any((resource) => resource['destination_id'] == row['id'])) {
      c.fail(409, 'Destination has attached resources, detach first.');
    }
    c.store.destinations.remove(row);
    return {'message': 'Deleted.'};
  });
}
