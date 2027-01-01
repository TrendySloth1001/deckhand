import 'dart:convert';

import '../core/api.dart';
import '../core/deployments.dart';
import '../core/logs.dart';
import '../core/serialize.dart';
import '../core/store.dart';
import '../core/validate.dart';
import '../data/domains.dart';
import '../data/factories.dart';
import 'application_fields.dart';
import 'lookup.dart';
import 'shared/tags.dart';

void registerApplications(Api api) {
  api.get(
    '/applications',
    (c) => [
      for (final app in c.store.applications)
        if (c.q('tag') == null || (app['_tags']! as List<Row>).any((tag) => tag['name'] == c.q('tag')))
          applicationJson(c, app),
    ],
  );
  for (final type in _createRules.keys) {
    api.post('/applications/$type', (c) => _create(c, type));
  }
  api.get('/applications/{uuid}', (c) => applicationJson(c, findApplication(c), detail: true));
  api.patch('/applications/{uuid}', _update);
  api.delete('/applications/{uuid}', (c) {
    final app = findApplication(c);
    removeResource(c.store, app);
    c.audit('api.application.deleted', type: 'application', resource: app);
    return {'message': 'Application deletion request queued.'};
  });
  api.get('/applications/{uuid}/logs', (c) {
    final app = findApplication(c);
    if (!_hasContainer(app)) c.fail(400, 'Application is not running.');
    final service = c.q('service_name');
    if (service != null && !'${app['docker_compose_raw'] ?? ''}'.contains('  $service:\n')) {
      c.fail(404, "No container found for service_name '$service'.");
    }
    return containerLogs(c, app);
  });
  _actions(api);
  _previews(api);
  _destinations(api);
}

bool _hasContainer(Row row) => !'${row['status']}'.startsWith('exited');

const _git = {
  'git_repository': 'required|string',
  'git_branch': 'required|string',
  'build_pack': 'required|string|in:nixpacks,railpack,static,dockerfile,dockercompose',
};

const _createRules = {
  'public': _git,
  'private-github-app': {..._git, 'github_app_uuid': 'required|string'},
  'private-gitea-app': {..._git, 'gitea_app_uuid': 'required|string'},
  'private-deploy-key': {..._git, 'private_key_uuid': 'required|string'},
  'dockerfile': {'dockerfile': 'required|string'},
  'dockerimage': {'docker_registry_image_name': 'required|string'},
};

Object? _create(Ctx c, String type) {
  c.requireInstantDeploy();
  c.requireJson();
  validate(
    c.body,
    {
      'name': 'string|min:3|max:255|name',
      'description': 'nullable|string',
      'project_uuid': 'required|string',
      'environment_name': 'string|nullable',
      'environment_uuid': 'string|nullable',
      'server_uuid': 'required|string',
      'destination_uuid': 'string',
      'autogenerate_domain': 'boolean',
      'tags': 'array|nullable',
    },
    allowed: {...applicationFields, ...applicationSettingFields, ...applicationCreateOnlyFields},
  );
  final (:environment, :destination) = findPlace(c);
  validate({...c.body, if (c.body['build_pack'] == 'dockercompose') 'ports_exposes': '80'}, _createRules[type]!);
  if (c.body['build_pack'] == 'dockercompose' && c.has('domains')) {
    _composeDomains();
  }
  _checkBase64(c, ['dockerfile', 'custom_labels', 'custom_nginx_configuration']);
  checkDomains(c, c.body['domains'] as String?);

  final store = c.store;
  final extra = <String, Object?>{};
  switch (type) {
    case 'private-github-app':
      final source =
          store.find(store.githubApps, '${c.body['github_app_uuid']}') ?? c.fail(404, 'Github App not found.');
      extra.addAll({'source_type': r'App\Models\GithubApp', 'source_id': source['id']});
    case 'private-gitea-app':
      final source = store.find(store.giteaApps, '${c.body['gitea_app_uuid']}') ?? c.fail(404, 'Gitea App not found.');
      extra.addAll({'source_type': r'App\Models\GiteaApp', 'source_id': source['id']});
    case 'private-deploy-key':
      final key = store.find(store.keys, '${c.body['private_key_uuid']}') ?? c.fail(404, 'Private Key not found.');
      extra['private_key_id'] = key['id'];
    case 'dockerfile' || 'dockerimage':
      extra['git_repository'] = 'coollabsio/coolify';
      extra['git_branch'] = 'main';
  }
  final uuid = store.newUuid();
  final pack = switch (type) {
    'dockerfile' || 'dockerimage' => type,
    _ => '${c.body['build_pack']}',
  };
  final repository = '${c.body['git_repository'] ?? ''}';
  final app = newApplication(
    store,
    uuid: uuid,
    name: c.filled('name')
        ? '${c.body['name']}'
        : type == 'dockerfile'
        ? 'dockerfile-$uuid'
        : type == 'dockerimage'
        ? 'docker-image-$uuid'
        : '${repository.split('/').last.replaceAll('.git', '')}:${c.body['git_branch']}-$uuid',
    environment: environment,
    destination: destination,
    buildPack: pack,
  );
  applyFields(c, app);
  app.addAll(extra);
  app['build_pack'] = pack;
  if (type == 'dockerimage') {
    app['docker_registry_image_tag'] ??= 'latest';
  }
  if (app['fqdn'] == null && pack != 'dockercompose' && c.boolean('autogenerate_domain', true)) {
    final server = store.serverOf(app);
    final wildcard = (server['settings']! as Row)['wildcard_domain'] as String?;
    app['fqdn'] = wildcard == null
        ? 'http://$uuid.${server['ip']}.sslip.example.com'
        : wildcard.replaceFirst('://', '://$uuid.');
  }
  if (pack == 'dockercompose') {
    app['docker_compose_raw'] = "services:\n  web:\n    image: 'registry.example.com/example/web:1.0'\n";
    app['docker_compose'] = app['docker_compose_raw'];
  }
  store.applications.add(app);
  attachTags(c, app, c.body['tags'] as List<Object?>? ?? const []);
  if (c.boolean('instant_deploy')) queueDeployment(store, app);
  c.audit('api.application.created', type: 'application', resource: app);
  return c.json({'uuid': uuid, 'domains': app['fqdn']}, 201);
}

Never _composeDomains() => throw ApiError.invalid({
  'domains': [
    'The domains field cannot be used for dockercompose applications. Use docker_compose_domains instead to set domains for individual services.',
  ],
});

/// These fields have to be base64. Coolify stores them decoded, except for the labels.
void _checkBase64(Ctx c, List<String> fields) {
  for (final field in fields) {
    final value = c.body[field];
    if (value == null) continue;
    try {
      final text = utf8.decode(base64.decode('$value'));
      if (field != 'custom_labels') c.body[field] = text;
    } on FormatException {
      throw ApiError.invalid({
        field: ['The $field should be base64 encoded.'],
      });
    }
  }
}

Object? _update(Ctx c) {
  c.requireJson();
  final app = findApplication(c);
  c.requireInstantDeploy();
  validate(c.body, {
    'name': 'string|min:3|max:255|name',
    'description': 'nullable|string',
    'watch_paths': 'string|nullable',
    'docker_compose_domains': 'array|nullable',
    'build_pack': 'string|in:nixpacks,railpack,static,dockerfile,dockercompose,dockerimage',
    'redirect': 'string|in:www,non-www,both',
    'health_check_type': 'string|in:http,cmd',
    ...each([
      'is_http_basic_auth_enabled',
      'health_check_enabled',
      ...applicationSettingFields.where((field) => field.startsWith('is_')),
    ], 'boolean'),
    ...each([
      'health_check_interval',
      'health_check_timeout',
      'health_check_retries',
      'health_check_start_period',
      'max_restart_count',
    ], 'integer|min:0'),
  }, plainMessages: true);
  _checkBase64(c, ['custom_nginx_configuration', 'dockerfile', 'custom_labels']);
  final unknown = c.body.keys.where(
    (field) => !applicationFields.contains(field) && !applicationSettingFields.contains(field),
  );
  if (unknown.isNotEmpty) {
    throw ApiError.invalid({
      for (final field in unknown)
        field: [field == 'fqdn' ? 'Use the domains field to set application URLs.' : 'This field is not allowed.'],
    });
  }
  if (c.has('dockerfile') && app['dockerfile'] == null) {
    throw ApiError.invalid({
      'dockerfile': ['The dockerfile can only be updated for applications created from a Dockerfile.'],
    });
  }
  if (c.body['is_http_basic_auth_enabled'] == true) {
    // Coolify sends these messages as texts, not as lists.
    final errors = {
      for (final field in ['http_basic_auth_username', 'http_basic_auth_password'])
        if (app[field] == null && !c.filled(field)) field: 'The $field is required.',
    };
    if (errors.isNotEmpty) throw ApiError.invalid(errors);
  }
  if (app['build_pack'] == 'dockercompose' && c.has('domains')) {
    _composeDomains();
  }
  checkDomains(c, c.body['domains'] as String?, except: app);
  _save(c, app);
  c.store.touch(app);
  c.audit('api.application.updated', type: 'application', resource: app);
  if (c.boolean('instant_deploy')) {
    final result = queueDeployment(c.store, app);
    if (result.status == 'skipped') return {'message': result.message};
  }
  return {'uuid': app['uuid']};
}

/// The order in which Coolify stores things decides what the new proxy labels contain.
void _save(Ctx c, Row app) {
  final settings = app['_settings']! as Row;
  final proxy = (c.store.serverOf(app)['proxy']! as Row)['type'] != 'NONE';
  final wasManaged = settings['is_container_label_readonly_enabled'] == true;
  final ports = app['ports_exposes'];
  final domains = c.body['domains'] as String?;
  final hasDomains = c.has('domains');
  if (hasDomains) c.body.remove('domains');
  if (c.body['docker_compose_domains'] case final List<Object?> sent) {
    final known = composeImages(app).keys.toSet();
    final kept = [
      for (final item in sent.cast<Row>())
        if (known.contains(item['name'])) item,
    ];
    c.body.remove('docker_compose_domains');
    if (kept.isNotEmpty) {
      final all = splitPorts([for (final item in kept) ?item['domain']].join(','), app['domain_port_overrides']);
      app['domain_port_overrides'] = all.ports;
      app['docker_compose_domains'] = jsonEncode({
        for (final item in kept)
          item['name']! as String: {
            'domain': splitPorts(item['domain'] as String?).domains ?? '',
            'redirect': ?item['redirect'],
          },
      });
    }
  }

  // The settings come first, and some of them make new labels from the old redirect.
  final redirect = app['redirect'];
  applyFields(c, app);
  final managed = settings['is_container_label_readonly_enabled'] == true;
  const inSettings = [
    'is_gzip_enabled',
    'is_stripprefix_enabled',
    'is_permanent_redirect_enabled',
    'traefik_certificate_resolver',
  ];
  if (managed && (!wasManaged || inSettings.any(c.has))) {
    app['custom_labels'] = proxyLabels({...app, 'redirect': redirect});
  }
  if (!proxy) return;
  if (hasDomains) {
    final split = splitPorts(domains, app['domain_port_overrides']);
    app['fqdn'] = split.domains;
    app['domain_port_overrides'] = split.ports;
  }
  if (managed &&
      (hasDomains ||
          c.has('noindex_domains') ||
          c.body.keys.any((field) => field.contains('http_basic_auth')) ||
          app['ports_exposes'] != ports)) {
    app['custom_labels'] = proxyLabels(app);
  }
}

void _actions(Api api) {
  Object? queue(Ctx c, {required bool restart}) {
    final app = findApplication(c);
    final result = queueDeployment(c.store, app, force: c.boolean('force'), restartOnly: restart);
    if (result.status == 'queued') {
      c.audit('api.application.${restart ? 'restarted' : 'deployed'}', type: 'application', resource: app);
    }
    return {
      'message': result.status == 'skipped'
          ? result.message
          : restart
          ? 'Restart request queued.'
          : 'Deployment request queued.',
      'deployment_uuid': result.uuid,
    };
  }

  api.post('/applications/{uuid}/start', (c) => queue(c, restart: false));
  api.post('/applications/{uuid}/restart', (c) => queue(c, restart: true));
  api.post('/applications/{uuid}/stop', (c) {
    final app = findApplication(c);
    stopLater(c.store, [app]);
    c.audit('api.application.stopped', type: 'application', resource: app);
    return {'message': 'Application stopping request queued.'};
  });

  List<Row> images(Ctx c, Row app) {
    final seen = <Object?>{};
    return [
      for (final row in deploymentsOf(c.store, app))
        if (row['status'] == 'finished' && row['pull_request_id'] == 0 && seen.add(row['commit'])) row,
    ];
  }

  api.get('/applications/{uuid}/rollback-images', (c) {
    final app = findApplication(c);
    final found = images(c, app).take(4).toList();
    final latest = found.firstOrNull;
    final current = _hasContainer(app) && latest != null ? latest['commit'] : null;
    return {
      'current': current,
      'images': [
        for (final row in found)
          {
            'tag': row['commit'],
            'created_at': rawStamp(DateTime.parse('${row['created_at']}')),
            'is_current': row['commit'] == current,
            'source': 'local',
          },
      ],
    };
  });
  api.post('/applications/{uuid}/rollback', (c) {
    c.requireJson();
    validate(c.body, {'commit': 'required|string'}, allowed: ['commit']);
    final app = findApplication(c);
    if (!images(c, app).any((row) => row['commit'] == c.body['commit'])) {
      throw ApiError.invalid({
        'commit': ['The commit is not a rollback image or a successful deployment of this application.'],
      });
    }
    final result = queueDeployment(c.store, app, commit: '${c.body['commit']}', rollback: true);
    c.audit('api.deployment.triggered', type: 'application', resource: app);
    return {'message': 'Rollback deployment queued.', 'deployment_uuid': result.uuid};
  });
}

List<Row> _asList(Row services) => [
  for (final service in services.entries) {'name': service.key, ...service.value as Row},
];

Row _previewJson(Row row) {
  final domains = row['docker_compose_domains'] as String?;
  return {
    'uuid': row['uuid'],
    'pull_request_id': row['pull_request_id'],
    'pull_request_html_url': row['pull_request_html_url'] == '' ? null : row['pull_request_html_url'],
    'git_type': row['git_type'],
    'status': row['status'],
    'domains': row['fqdn'],
    'docker_compose_domains': domains == null ? null : _asList(jsonDecode(domains) as Row),
    'domain_port_overrides': row['domain_port_overrides'],
    'docker_registry_image_tag': row['docker_registry_image_tag'],
    'last_online_at': row['last_online_at'],
    'created_at': row['created_at'],
    'updated_at': row['updated_at'],
  };
}

void _previews(Api api) {
  const path = '/applications/{uuid}/previews';
  List<Row> listOf(Row app) => app['_previews']! as List<Row>;
  Row find(Ctx c, Row app) {
    final id = int.tryParse(c.p('pull_request_id')) ?? 0;
    if (id <= 0 || id > 2147483647) c.fail(422, 'Invalid pull_request_id.');
    return listOf(app).where((row) => row['pull_request_id'] == id).firstOrNull ?? c.fail(404, 'Preview not found.');
  }

  api.get(path, (c) => [...listOf(findApplication(c)).map(_previewJson)]);
  api.get('$path/{pull_request_id}', (c) => _previewJson(find(c, findApplication(c))));
  api.get('$path/{pull_request_id}/logs', (c) {
    final app = findApplication(c);
    if (!_hasContainer(find(c, app))) c.fail(400, 'Application is not running.');
    return containerLogs(c, app);
  });
  api.post(path, (c) {
    final app = findApplication(c);
    final isImage = app['build_pack'] == 'dockerimage';
    validate(c.body, {
      'pull_request_id': 'required|integer|min:1|max:2147483647',
      'pull_request_html_url': 'nullable|url|max:2048',
      'force': 'boolean',
      'instant_deploy': 'boolean',
      if (isImage) ...{
        'git_type': 'missing',
        'commit': 'missing',
        'docker_tag': 'nullable|string|max:128',
      } else ...{
        'git_type': 'nullable|string|in:github,gitlab,gitea,bitbucket',
        'commit': 'nullable|string|min:7|max:40',
        'docker_tag': 'missing',
      },
    }, plainMessages: true);
    final id = int.parse('${c.body['pull_request_id']}');
    final existing = listOf(app).where((row) => row['pull_request_id'] == id).firstOrNull;
    final type =
        c.body['git_type'] ??
        existing?['git_type'] ??
        switch ('${app['source_type']}'.split(r'\').last) {
          'GithubApp' => 'github',
          'GiteaApp' => 'gitea',
          _ => null,
        };
    final tag = c.body['docker_tag'] as String?;
    if (!isImage && type == null) {
      throw ApiError.invalid({
        'git_type': ['The git type field is required for applications without a GitHub, GitLab, or Gitea App source.'],
      });
    }
    if (isImage && tag == null && existing == null) {
      throw ApiError.invalid({
        'docker_tag': ['The docker tag field is required for a new Docker Image preview.'],
      });
    }
    if (!c.token.can('write') && (existing == null || c.filled('commit'))) {
      c.fail(
        403,
        'Missing required permissions: write. Opening a preview, changing its pull request URL, git type, or docker tag, or choosing a commit needs the write permission. The deploy permission only redeploys an existing preview.',
      );
    }
    final host = hostsOf(app).firstOrNull;
    final preview = existing ?? newPreview(c.store, pullRequestId: id, fqdn: host == null ? null : 'https://$id.$host');
    if (existing == null) listOf(app).add(preview);
    preview.addAll({
      if (c.filled('pull_request_html_url')) 'pull_request_html_url': c.body['pull_request_html_url'],
      if (!isImage) 'git_type': type,
      'docker_registry_image_tag': ?tag,
    });
    final status = existing == null ? 201 : 200;
    if (!c.boolean('instant_deploy', true)) {
      return c.json({
        'message': existing == null ? 'Preview created.' : 'Preview updated.',
        'deployment_uuid': null,
        'preview': _previewJson(preview),
      }, status);
    }
    final result = queueDeployment(
      c.store,
      app,
      force: c.boolean('force'),
      pullRequestId: id,
      commit: c.body['commit'] as String?,
      gitType: preview['git_type'] as String?,
      dockerTag: preview['docker_registry_image_tag'] as String?,
    );
    final queued = result.status == 'queued';
    return c.json({
      'message': queued ? 'Preview deployment queued.' : result.message,
      'deployment_uuid': queued ? result.uuid : null,
      'preview': _previewJson(preview),
    }, status);
  });
  api.patch('$path/{pull_request_id}', (c) {
    final app = findApplication(c);
    final preview = find(c, app);
    final compose = app['build_pack'] == 'dockercompose';
    final field = compose ? 'docker_compose_domains' : 'domains';
    if (!c.has(field)) {
      throw ApiError.invalid({
        field: ['The ${field.replaceAll('_', ' ')} field must be present.'],
      });
    }
    validate(c.body, {
      if (compose) ...{
        'docker_compose_domains': 'array',
        'domains': 'missing',
      } else ...{
        'domains': 'nullable|string',
        'docker_compose_domains': 'missing',
      },
      'force_domain_override': 'boolean',
    }, plainMessages: true);
    final ({String? domains, Map<String, int>? ports}) split;
    if (compose) {
      final sent = (c.body[field]! as List<Object?>).cast<Row>();
      final known = [
        for (final service in composeImages(app).entries)
          if (!isDatabaseImage(service.value)) service.key,
      ];
      if (sent.any((item) => !known.contains(item['name']))) {
        throw ApiError.invalid({
          field: ['One or more Docker Compose services are invalid.'],
        });
      }
      // Services that are left out lose their domains.
      final services = {
        for (final name in known) name: <String, Object?>{'domain': ''},
        for (final item in sent)
          item['name']! as String: <String, Object?>{
            'domain': splitPorts(item['domain'] as String?).domains ?? '',
            'redirect': ?item['redirect'],
          },
      };
      split = splitPorts([for (final item in sent) ?item['domain']].join(','));
      preview['docker_compose_domains'] = jsonEncode(services);
    } else {
      checkDomains(c, c.body['domains'] as String?, except: app);
      split = splitPorts(c.body['domains'] as String?);
    }
    preview['fqdn'] = split.domains;
    preview['domain_port_overrides'] = split.ports;
    c.store.touch(preview);
    c.audit('api.application.preview_updated', type: 'application', resource: app);
    final json = _previewJson(preview);
    return {
      for (final key in ['uuid', 'pull_request_id', 'domains', 'docker_compose_domains', 'domain_port_overrides'])
        key: json[key],
    };
  });
  api.delete('$path/{pull_request_id}', (c) {
    final app = findApplication(c);
    listOf(app).remove(find(c, app));
    c.audit('api.application.preview_deleted', type: 'application', resource: app);
    return {'message': 'Preview deletion request queued.'};
  });
}

void _destinations(Api api) {
  const path = '/applications/{uuid}/destinations';
  Row json(Ctx c, Row row, {required bool primary}) => {
    'uuid': row['uuid'],
    'name': row['name'],
    'network': row['network'],
    'server_uuid': c.store.byId(c.store.servers, row['server_id'])?['uuid'],
    'server_id': row['server_id'],
    'is_primary': primary,
  };
  api.get(path, (c) {
    final app = findApplication(c);
    return [
      json(c, c.store.destinationOf(app), primary: true),
      for (final row in app['_additional']! as List<Row>) json(c, row, primary: false),
    ];
  });
  api.post(path, (c) {
    c.requireJson();
    validate(c.body, {'destination_uuid': 'required|string'}, allowed: ['destination_uuid']);
    final app = findApplication(c);
    final target =
        c.store.find(c.store.destinations, c.body['destination_uuid'] as String?) ??
        c.fail(404, 'Destination not found.');
    final primary = c.store.destinationOf(app);
    final additional = app['_additional']! as List<Row>;
    if (target == primary) {
      c.fail(422, 'Destination is already the primary destination.');
    }
    if (additional.contains(target)) {
      c.fail(422, 'Destination is already attached.');
    }
    if (target['server_id'] == primary['server_id']) {
      c.fail(422, 'Cannot attach a destination on the same server as the primary destination.');
    }
    additional.add(target);
    return c.json({'message': 'Destination attached.', 'uuid': target['uuid']}, 201);
  });
  api.delete('$path/{destination_uuid}', (c) {
    final app = findApplication(c);
    final target = c.store.find(c.store.destinations, c.p('destination_uuid'));
    if (target == c.store.destinationOf(app)) {
      c.fail(422, 'Cannot remove the primary destination.');
    }
    if (!(app['_additional']! as List<Row>).remove(target)) {
      c.fail(404, 'Destination not found.');
    }
    return {'message': 'Destination detached.'};
  });
}
