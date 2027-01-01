import 'dart:convert';

import 'client.dart';

/// A readable id of the made-up data.
String id(String name) => name.padRight(24, '0').substring(0, 24);

String _base64(String text) => base64.encode(utf8.encode(text));

const _multipart =
    '--x\r\nContent-Disposition: form-data; name="upload_id"\r\n\r\nabc\r\n'
    '--x\r\nContent-Disposition: form-data; name="file"; filename="dump.sql"\r\n'
    'Content-Type: application/octet-stream\r\n\r\nSELECT 1;\r\n--x--\r\n';
const multipartType = 'multipart/form-data; boundary=x';

/// The value of a path parameter, by the start of the path it is in.
String parameter(String path, String name) => switch (name) {
  'uuid' => switch (path.split('/')[1]) {
    'applications' || '{resource_type}' => id('appstorefront'),
    'databases' => id('dbshoppostgres'),
    'services' => id('servicewiki'),
    'servers' => id('servermain'),
    'projects' => id('projectshop'),
    'destinations' => id('destinationmain'),
    'deployments' => path.contains('/applications/') ? id('appstorefront') : id('deployfinished'),
    's3-storages' => id('storagebackups'),
    'cloud-tokens' => id('cloudtokenhetzner'),
    'cloud-init-scripts' => id('cloudinitbasic'),
    'tags' => id('tagweb'),
    'security' => path.contains('integration') ? id('integrationdns') : id('keyunused'),
    _ => throw ArgumentError(path),
  },
  'id' => '0',
  'server_uuid' => id('servermain'),
  'environment_name_or_uuid' => 'production',
  'resource_type' => 'applications',
  'app_uuid' => id('subwikiweb'),
  'database_uuid' => id('subwikipostgres'),
  'env_uuid' => id(
    path.startsWith('/databases')
        ? 'envvarpostgres'
        : path.startsWith('/services')
        ? 'envvarwiki'
        : 'envvarnode',
  ),
  'storage_uuid' => id(
    path.startsWith('/databases')
        ? 'volumeshoppostgres'
        : path.startsWith('/services')
        ? 'volumewiki'
        : 'volumestorefront',
  ),
  'task_uuid' => id(path.startsWith('/services') ? 'taskreindex' : 'taskcache'),
  'tag_uuid' => id(path.startsWith('/databases') ? 'tagproduction' : 'tagweb'),
  'hostname' => path.startsWith('/services') ? 'wiki.example.com' : 'shop.example.com',
  'pull_request_id' => '41',
  'scheduled_backup_uuid' => id('backupnightly'),
  'execution_uuid' => id('backuprun0'),
  'registry' => 'registry.example.com',
  'github_app_id' => '2',
  'gitlab_app_id' => '1',
  'owner' => 'acme-example',
  'repo' => 'storefront',
  _ => throw ArgumentError('$path $name'),
};

/// The query of routes that need one.
String queryOf(String method, String path) {
  final provider = RegExp('^/(hetzner|vultr|digitalocean|hostinger)/').firstMatch(path)?[1];
  if (provider != null) return '?cloud_provider_token_uuid=${id('cloudtoken$provider')}';
  return switch ('$method $path') {
    'GET /servers/import/check' => '?server_uuid=new&ip=192.0.2.60',
    'DELETE /servers/{uuid}' => '?force=true',
    'GET /services/{uuid}/logs' => '?sub_service_name=wiki',
    _ => '',
  };
}

final _place = {'project_uuid': id('projectshop'), 'server_uuid': id('servermain'), 'environment_name': 'production'};
const _git = {'git_repository': 'https://git.example.com/a/b', 'git_branch': 'main', 'build_pack': 'nixpacks'};
const _env = {'key': 'NEW_KEY', 'value': 'x'};
const _provider = {
  'hetzner': {'location': 'ex1', 'server_type': 'small', 'image': 1001},
  'digitalocean': {'region': 'ex1', 'size': 's', 'image': 2001},
  'vultr': {'region': 'ex1', 'plan': 'p', 'os_id': 2284},
  'hostinger': {'item_id': 'i', 'data_center_id': 1, 'template_id': 1077},
};

/// A valid body for a route, or null when it takes none.
Object? bodyOf(String method, String path) {
  if (method == 'GET' || method == 'DELETE') return null;
  final provider = path.split('/').last;
  if (method == 'POST' && _provider.containsKey(provider)) {
    return {
      ..._provider[provider]!,
      'cloud_provider_token_uuid': id('cloudtoken$provider'),
      'private_key_uuid': id('keymain'),
    };
  }
  if (path.startsWith('/notifications/')) return {'deployment_success_${provider}_notifications': true};
  if (method == 'POST' && path.startsWith('/databases/') && !path.contains('{')) return _place;
  final kind = RegExp(r'^/(applications|databases|services)/\{uuid\}/').firstMatch(path)?[1];
  final existingEnv = {
    'key': switch (kind) {
      'applications' => 'NODE_ENV',
      'databases' => 'TZ',
      _ => 'SERVICE_FQDN_WIKI',
    },
    'value': 'new',
  };
  final inKind = kind == null ? null : path.substring('/$kind/{uuid}'.length);
  final shared = switch ('$method $inKind') {
    'POST /envs' => _env,
    'PATCH /envs' => existingEnv,
    'PATCH /envs/bulk' => {
      'data': [_env, existingEnv],
    },
    'POST /storages' => {
      'type': 'persistent',
      'name': 'extra',
      'mount_path': '/extra',
      if (kind == 'services') 'resource_uuid': id('subwikiweb'),
    },
    'PATCH /storages' => {'uuid': parameter(path, 'storage_uuid'), 'type': 'persistent', 'mount_path': '/moved'},
    'PUT /storages/{storage_uuid}/backups' => {'frequency': 'daily'},
    'POST /tags' => {'tag_name': 'fresh'},
    'POST /move' => {'environment_uuid': id('envshopstaging')},
    'POST /migrate' || 'POST /clone' => {'destination_uuid': id('destinationedge')},
    'POST /dns' => {'hostname': parameter(path, 'hostname')},
    'POST /dns/replace' => {'hostname': parameter(path, 'hostname'), 'record_id': 'r', 'current': '198.51.100.1'},
    'POST /scheduled-tasks' => {'name': 'New task', 'command': 'true', 'frequency': 'daily'},
    'PATCH /scheduled-tasks/{task_uuid}' => {'name': 'Renamed'},
    'POST /imports' || 'POST /databases/{database_uuid}/imports' => {'source': 'server', 'path': '/tmp/dump.sql'},
    _ => null,
  };
  if (shared != null) return shared;
  return switch ('$method $path') {
    'POST /api/feedback' => {'content': 'This is long enough.'},
    'PATCH /team' => {'scan_images_on_new_servers': true},
    'PATCH /settings/email' => {'smtp_host': 'mail.example.com'},
    'POST /team/envs' ||
    'POST /projects/{uuid}/envs' ||
    'POST /projects/{uuid}/environments/{environment_name_or_uuid}/envs' ||
    'POST /servers/{uuid}/envs' => _env,
    _ when method == 'PATCH' && path.endsWith('/envs/{env_id}') => {'value': 'new'},
    'POST /projects' || 'POST /projects/{uuid}/environments' || 'POST /tags' => {'name': 'something-new'},
    'PATCH /projects/{uuid}' ||
    'PATCH /projects/{uuid}/environments/{environment_name_or_uuid}' ||
    'PATCH /security/keys/{uuid}' ||
    'PATCH /security/integration-tokens/{uuid}' ||
    'PATCH /cloud-tokens/{uuid}' ||
    'PATCH /cloud-init-scripts/{uuid}' ||
    'PATCH /s3-storages/{uuid}' ||
    'PATCH /destinations/{uuid}' ||
    'PATCH /servers/{uuid}' ||
    'PATCH /tags/{uuid}' ||
    'PATCH /applications/{uuid}' ||
    'PATCH /databases/{uuid}' ||
    'PATCH /services/{uuid}' ||
    'PATCH /github-apps/{github_app_id}' ||
    'PATCH /gitlab-apps/{gitlab_app_id}' => {'name': 'renamed'},
    'POST /security/keys' => {'private_key': '-----BEGIN FAKE KEY-----\nFAKE\n-----END FAKE KEY-----'},
    'POST /security/integration-tokens' => {'provider': 'cloudflare', 'name': 'New', 'token': 'FAKE'},
    'POST /cloud-tokens' => {'provider': 'hetzner', 'name': 'New', 'token': 'FAKE'},
    'POST /cloud-init-scripts' => {'name': 'New', 'script': '#cloud-config\n'},
    'POST /s3-storages' => {
      'name': 'New storage',
      'endpoint': 'https://s3.example.com',
      'bucket': 'b',
      'region': 'r',
      'key': 'FAKE',
      'secret': 'FAKE',
    },
    'POST /deploy' => {'uuid': id('appstorefront')},
    'PATCH /servers/{uuid}/docker-cleanup' => {'docker_cleanup_threshold': 70},
    'PATCH /servers/{uuid}/log-drains' => {'logdrain_axiom_domain': 'api.example.com'},
    'PATCH /servers/{uuid}/sentinel' => {'is_metrics_enabled': false},
    'PATCH /servers/{uuid}/image-scanning' => {'image_scan_memory_mb': 4096},
    'PATCH /servers/{uuid}/cloudflare-tunnel' => {'is_cloudflare_tunnel': true},
    'POST /servers/{server_uuid}/destinations' => {'network': 'second'},
    'POST /servers/{uuid}/registries' => {'registry': 'ghcr.io', 'username': 'bot', 'password': 'FAKE'},
    'PATCH /servers/{uuid}/proxy' => {'generate_exact_labels': true},
    'PUT /servers/{uuid}/proxy/configuration' => {'configuration': _base64('services: {}')},
    'POST /servers' => {'ip': '192.0.2.50', 'private_key_uuid': id('keymain')},
    'POST /servers/import' => {
      'bundle': {
        'server': {'name': 'moved', 'ip': '192.0.2.51'},
      },
    },
    'POST /servers/{uuid}/migrate' => {'target_url': 'https://other.example.com', 'target_token': 'FAKE'},
    'POST /applications/public' => {..._place, ..._git},
    'POST /applications/private-github-app' => {..._place, ..._git, 'github_app_uuid': id('githubapp')},
    'POST /applications/private-gitea-app' => {..._place, ..._git, 'gitea_app_uuid': id('giteaapp')},
    'POST /applications/private-deploy-key' => {..._place, ..._git, 'private_key_uuid': id('keymain')},
    'POST /applications/dockerfile' => {..._place, 'dockerfile': _base64('FROM alpine')},
    'POST /applications/dockerimage' => {..._place, 'docker_registry_image_name': 'nginx'},
    'PATCH /{resource_type}/{uuid}/secret-manager' => {'integration_token_uuid': id('integrationsecrets')},
    'POST /{resource_type}/{uuid}/secret-manager/references' => {'key': 'API_KEY'},
    'POST /applications/{uuid}/rollback' => {'commit': '3f9c2ab7d1e04856b9a7c0d2e4f6183b5a7c9e01'},
    'POST /applications/{uuid}/destinations' => {'destination_uuid': id('destinationedge')},
    'POST /applications/{uuid}/previews' => {'pull_request_id': 50},
    'PATCH /applications/{uuid}/previews/{pull_request_id}' => {'domains': 'https://pr.example.com'},
    'POST /github-apps' => {
      'name': 'new',
      'html_url': 'https://github.example.com',
      'app_id': 1,
      'installation_id': 2,
      'client_id': 'c',
      'client_secret': 'FAKE',
      'webhook_secret': 'FAKE',
      'private_key_uuid': id('keygithub'),
    },
    'POST /gitlab-apps' => {'name': 'new', 'html_url': 'https://gitlab2.example.com'},
    'POST /databases/{uuid}/backups' => {'frequency': 'hourly'},
    'PATCH /databases/{uuid}/backups/{scheduled_backup_uuid}' => {'enabled': false},
    'POST /services' => {..._place, 'docker_compose_raw': _base64("services:\n  web:\n    image: nginx\n")},
    'PATCH /services/{uuid}/applications/{app_uuid}' ||
    'PATCH /services/{uuid}/databases/{database_uuid}' => {'description': 'Changed'},
    'POST /sentinel/push' => {'containers': <Object?>[]},
    _ => null,
  };
}

/// The body of an upload, which is a form.
String? rawBodyOf(String path) => path.endsWith('/uploads') ? _multipart : null;

/// Makes what a route needs to answer, and returns path parameters it found.
Future<Map<String, String>> prepare(Client client, String method, String path) async {
  Map<String, Object?> object(Answer answer) => answer.body! as Map<String, Object?>;
  final key = '$method $path';
  if (path.contains('{env_id}')) {
    final list = path.replaceAll('/{env_id}', '').replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => parameter(path, m[1]!));
    final rows = (await client.get(list)).body! as List<Object?>;
    return {'env_id': '${(rows.first! as Map)['id']}'};
  }
  if (path.endsWith('/imports/{activity_id}')) {
    final url = path
        .replaceAll('/{activity_id}', '')
        .replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => parameter(path, m[1]!));
    final made = await client.post(url, {'source': 'server', 'path': '/tmp/dump.sql'});
    return {'activity_id': '${object(made)['id']}'};
  }
  if (method != 'PUT' && RegExp(r'^/(databases|services)/.*storage_uuid\}/backups').hasMatch(path)) {
    final url = path
        .substring(0, path.indexOf('/backups') + 8)
        .replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => parameter(path, m[1]!));
    await client.call('PUT', url, body: {'frequency': 'daily'});
    return {};
  }
  if (method == 'DELETE' && path.endsWith('/storages/{storage_uuid}') && path.startsWith('/applications')) {
    return {'storage_uuid': id('filestorefront')};
  }
  switch (key) {
    case 'POST /deployments/{uuid}/cancel':
      final made = object(await client.post('/applications/${id('appresizer')}/start'));
      return {'uuid': '${made['deployment_uuid']}'};
    case 'DELETE /projects/{uuid}':
      return {'uuid': id('projectempty')};
    case 'DELETE /projects/{uuid}/environments/{environment_name_or_uuid}':
      return {'uuid': id('projectempty')};
    case 'DELETE /destinations/{uuid}':
      final made = object(await client.post('/servers/${id('servermain')}/destinations', {'network': 'spare'}));
      return {'uuid': '${made['uuid']}'};
    case 'DELETE /security/integration-tokens/{uuid}':
      final made = object(
        await client.post('/security/integration-tokens', {'provider': 'cloudflare', 'name': 'New', 'token': 'FAKE'}),
      );
      return {'uuid': '${made['uuid']}'};
    case 'DELETE /applications/{uuid}/destinations/{destination_uuid}':
      final target = id('destinationedge');
      await client.post('/applications/${id('appstorefront')}/destinations', {'destination_uuid': target});
      return {'destination_uuid': target};
    case 'DELETE /github-apps/{github_app_id}':
      return {'github_app_id': '0'};
    case 'POST /databases/{uuid}/start':
      return {'uuid': id('dbstagingmysql')};
    case 'POST /services/{uuid}/start':
      return {'uuid': id('serviceregistry')};
  }
  return {};
}
