import 'dart:convert';

import '../core/api.dart';
import '../core/serialize.dart';
import '../core/store.dart';
import '../core/validate.dart';
import '../data/seed_settings.dart';

/// Keys, S3 storages, notifications, e-mail and the tokens of other services.
void registerSettings(Api api) {
  _keys(api);
  _storages(api);
  _notifications(api);
  _integrationTokens(api);
  _cloudTokens(api);
  _cloudInitScripts(api);
}

void _keys(Api api) {
  Row json(Ctx c, Row key) => clean(key, hide: [if (!c.sensitive) 'private_key']);
  Row find(Ctx c) => c.store.find(c.store.keys, c.p('uuid')) ?? c.fail(404, 'Private Key not found.');
  const rules = {'name': 'string|min:3|max:255|name', 'description': 'nullable|string', 'private_key': 'string'};
  api.get('/security/keys', (c) => [for (final key in c.store.keys) json(c, key)]);
  api.get('/security/keys/{uuid}', (c) => json(c, find(c)));
  api.post('/security/keys', (c) {
    c.requireJson();
    validate(c.body, {...rules, 'private_key': 'required|string'});
    var text = '${c.body['private_key']}';
    if (!text.startsWith('-----BEGIN')) {
      try {
        text = utf8.decode(base64.decode(text));
      } on FormatException {
        // Checked below.
      }
    }
    if (!text.startsWith('-----BEGIN')) {
      c.fail(422, 'The private key is not valid.');
    }
    if (c.store.keys.any((row) => row['private_key'] == text)) {
      c.fail(422, 'Private key already exists.');
    }
    final base = c.store.base();
    final key = <String, Object?>{
      ...base,
      'name': c.filled('name') ? c.body['name'] : 'quiet-example-key',
      'description': c.filled('description') ? c.body['description'] : 'Created by Coolify via API',
      'private_key': text,
      'public_key': 'ssh-ed25519 FAKEPUBLICKEY${base['uuid']}',
      'fingerprint': 'SHA256:FAKE${base['uuid']}',
      'key_type': 'ed25519',
      'key_bits': 256,
      'is_weak': false,
      'is_git_related': false,
      'team_id': c.store.team['id'],
    };
    c.store.keys.add(key);
    c.audit('api.private_key.created', type: 'private_key', resource: key);
    return c.json({'uuid': key['uuid']}, 201);
  });
  api.patch('/security/keys/{uuid}', (c) {
    c.requireJson();
    validate(c.body, rules, allowed: rules.keys);
    final key = find(c)..addAll(c.body);
    c.store.touch(key);
    c.audit('api.private_key.updated', type: 'private_key', resource: key);
    return c.json({'uuid': key['uuid']}, 201);
  });
  api.delete('/security/keys/{uuid}', (c) {
    final key = find(c);
    if (c.store.servers
        .followedBy(c.store.applications)
        .followedBy(c.store.githubApps)
        .any((row) => row['private_key_id'] == key['id'])) {
      throw ApiError(422, {
        'message': 'Private Key is in use and cannot be deleted.',
        'details': 'This private key is currently being used by servers, applications, or Git integrations.',
      });
    }
    c.store.keys.remove(key);
    c.audit('api.private_key.deleted', type: 'private_key', resource: key);
    return {'message': 'Private Key deleted.'};
  });
}

/// An SFTP storage logs in with a private key or with a password. Choosing a key clears the password.
Row _sftpLogin(Ctx c, [String saved = '']) {
  if (c.filled('private_key_uuid')) return {'private_key_uuid': c.body['private_key_uuid'], 'secret': ''};
  if (c.filled('secret')) return {'private_key_uuid': null, 'secret': c.body['secret']};
  if (c.has('private_key_uuid') && saved.isEmpty) {
    throw ApiError.invalid({
      'secret': ['Send a password (secret) to log in without a private key.'],
    });
  }
  return {if (c.has('private_key_uuid')) 'private_key_uuid': null, 'secret': saved};
}

void _storages(Api api) {
  Row json(Ctx c, Row row) => clean(
    row,
    hide: [
      'id',
      if (!c.sensitive) ...['key', 'secret'],
      if (row['type'] != 'sftp') ...['private_key_uuid', 'sftp_host_key'],
    ],
  );
  Row find(Ctx c) => c.store.find(c.store.s3Storages, c.p('uuid')) ?? c.fail(404, 'S3 storage not found.');
  const common = {'name': 'string|min:3|max:255|name', 'description': 'nullable|string', 'is_usable': 'boolean'};
  Map<String, String> connection(Object? type) => switch (type) {
    's3' => {
      'endpoint': 'string|url',
      'bucket': 'string',
      'region': 'string',
      'key': 'string',
      'secret': 'string',
      'use_path_style_endpoint': 'boolean',
      'skip_tls_verification': 'boolean',
    },
    'sftp' => {
      'endpoint': 'string',
      'key': 'string',
      'secret': 'nullable|string|max:255',
      'private_key_uuid': 'nullable|string',
    },
    _ => {'endpoint': 'string', 'key': 'string', 'secret': 'string'},
  };
  const path = '/s3-storages';
  api.get(path, (c) => [for (final row in c.store.s3Storages) json(c, row)]);
  api.get('$path/{uuid}', (c) => json(c, find(c)));
  api.post(path, (c) {
    c.requireJson();
    final type = c.body['type'] ?? 's3';
    final rules = {...common, ...connection(type), 'type': 'string|in:s3,sftp,ftps,webdav'};
    validate(c.body, {
      ...rules,
      for (final field in [
        'name',
        'endpoint',
        'key',
        if (type != 'sftp') 'secret',
        if (type == 's3') ...['bucket', 'region'],
      ])
        field: 'required|${rules[field]}',
      if (type == 'sftp') 'secret': 'required_without:private_key_uuid|nullable|string',
    }, allowed: rules.keys);
    final row = <String, Object?>{
      ...c.store.base(),
      'type': type,
      'name': null,
      'description': null,
      'endpoint': null,
      'bucket': null,
      'region': 'us-east-1',
      'key': null,
      'secret': '',
      'use_path_style_endpoint': true,
      'skip_tls_verification': false,
      'private_key_uuid': null,
      'sftp_host_key': null,
      'is_usable': false,
      'unusable_email_sent': false,
      'team_id': c.store.team['id'],
      ...c.body,
      if (type == 'sftp') ..._sftpLogin(c),
    };
    c.store.s3Storages.add(row);
    c.audit('api.s3_storage.created', type: 's3_storage', resource: row);
    return c.json({'uuid': row['uuid']}, 201);
  });
  api.patch('$path/{uuid}', (c) {
    c.requireJson();
    final row = find(c);
    final rules = {...common, ...connection(row['type'])};
    validate(c.body, rules, allowed: rules.keys);
    final login = row['type'] == 'sftp' ? _sftpLogin(c, '${row['secret'] ?? ''}') : const <String, Object?>{};
    row.addAll({...c.body, ...login});
    c.store.touch(row);
    c.audit('api.s3_storage.updated', type: 's3_storage', resource: row);
    return {'uuid': row['uuid']};
  });
  api.delete('$path/{uuid}', (c) {
    final row = find(c);
    c.store.s3Storages.remove(row);
    c.audit('api.s3_storage.deleted', type: 's3_storage', resource: row);
    return {'message': 'S3 storage deleted.'};
  });
  api.post('$path/{uuid}/validate', (c) {
    final row = find(c);
    // The made-up archive never answers, to show how a failure looks.
    final valid = row['uuid'] != uid('storagearchive');
    row['is_usable'] = valid;
    return {
      'valid': valid,
      'message': valid
          ? '${const {'sftp': 'SFTP', 'ftps': 'FTPS', 'webdav': 'WebDAV'}[row['type']] ?? 'S3'} storage connection is valid.'
          : 'Error executing "ListObjectsV2": the access key does not exist (403 Forbidden).',
    };
  });
}

/// The rules follow from the values: flags, numbers and texts.
Map<String, String> _rulesOf(Row settings) => {
  for (final MapEntry(:key, :value) in settings.entries)
    if (key != 'id' && key != 'team_id')
      key: switch (key) {
        'smtp_port' => 'nullable|integer|min:1|max:65535',
        'smtp_timeout' => 'nullable|integer|min:0',
        'smtp_encryption' => 'nullable|string|in:starttls,tls,none',
        'smtp_recipients' => 'nullable|string|max:1000',
        _ when value is bool => 'boolean',
        _ when key.endsWith('_url') => 'nullable|url',
        _ when key.endsWith('from_address') => 'nullable|email',
        _ => 'nullable|string|max:255',
      },
};

void _notifications(Api api) {
  Row json(Ctx c, Row row) => clean(row, hide: c.sensitive ? const [] : notificationSecrets);
  for (final channel in notificationChannels) {
    api.get('/notifications/$channel', (c) => json(c, c.store.notifications[channel]!));
    api.patch('/notifications/$channel', (c) {
      c.requireJson();
      final row = c.store.notifications[channel]!;
      final rules = _rulesOf(row);
      validate(c.body, rules, allowed: rules.keys, plainMessages: true);
      row.addAll(c.body);
      c.audit('api.notification.${channel}_updated', type: 'notification');
      return json(c, row);
    });
  }
  api.get('/settings/email', (c) => json(c, c.store.emailSettings));
  api.patch('/settings/email', (c) {
    final rules = _rulesOf(c.store.emailSettings);
    validate(c.body, rules);
    // Fields Coolify does not know are ignored here.
    for (final field in rules.keys) {
      if (c.has(field)) c.store.emailSettings[field] = c.body[field];
    }
    c.audit('api.instance_email_settings.updated', type: 'instance_settings');
    return json(c, c.store.emailSettings);
  });
}

void _integrationTokens(Api api) {
  const path = '/security/integration-tokens';
  List<Row> zones(Ctx c, Row token) => [
    for (final zone in c.store.dnsZones)
      if (zone['_token'] == token) zone,
  ];
  Row json(Ctx c, Row row) {
    final metadata = row['metadata']! as Row;
    return {
      for (final key in ['uuid', 'name', 'provider', 'capabilities']) key: row[key],
      if (row['provider'] == 'cloudflare') ...{
        'automatic_dns': metadata['automatic_dns'] ?? true,
        'proxied_dns': metadata['proxied_dns'] ?? false,
        'dns_zones_count': zones(c, row).length,
        'zones_synced_at': metadata['zones_synced_at'],
      },
      'created_at': row['created_at'],
      'updated_at': row['updated_at'],
    };
  }

  Row find(Ctx c) =>
      c.store.find(c.store.integrationTokens, c.p('uuid')) ?? c.fail(404, 'Integration token not found.');
  Map<String, String> rules(Object? provider) => {
    'name': 'string|max:255',
    'token': 'nullable|string',
    'capabilities': 'array',
    ...provider == 'cloudflare'
        ? {'metadata': 'missing', 'automatic_dns': 'boolean', 'proxied_dns': 'boolean'}
        : {'automatic_dns': 'missing', 'proxied_dns': 'missing'},
  };
  void apply(Ctx c, Row row) {
    for (final field in ['name', 'token', 'capabilities']) {
      if (c.filled(field)) row[field] = c.body[field];
    }
    final metadata = row['metadata']! as Row;
    if (c.body['metadata'] case final Row values) metadata.addAll(values);
    for (final field in ['automatic_dns', 'proxied_dns']) {
      if (c.has(field)) metadata[field] = c.body[field];
    }
  }

  api.get(path, (c) => [for (final row in c.store.integrationTokens) json(c, row)]);
  api.get('$path/{uuid}', (c) => json(c, find(c)));
  api.post(path, (c) {
    c.requireJson();
    final provider = c.body['provider'];
    final all = {
      ...rules(provider),
      'provider': 'required|string|in:cloudflare,doppler,infisical,vault',
      'name': 'required|string|max:255',
      'token': 'required|string',
    };
    validate(c.body, all, allowed: {...all.keys, 'metadata'});
    final row = <String, Object?>{
      ...c.store.base(),
      'provider': provider,
      'capabilities': provider == 'cloudflare' ? ['dns'] : ['secrets'],
      'metadata': <String, Object?>{},
    };
    apply(c, row);
    c.store.integrationTokens.add(row);
    return c.json({'uuid': row['uuid']}, 201);
  });
  api.patch('$path/{uuid}', (c) {
    final row = find(c);
    c.requireJson();
    final all = rules(row['provider']);
    validate(c.body, all, allowed: {...all.keys, 'metadata'});
    apply(c, row);
    c.store.touch(row);
    return json(c, row);
  });
  api.delete('$path/{uuid}', (c) {
    final row = find(c);
    for (final resource in c.store.resources) {
      final manager = resource['_secretManager'] as Row?;
      if (manager?['integration_token_uuid'] == row['uuid'] ||
          (resource['_dns']! as List<Row>).any((record) => record['integration_token_uuid'] == row['uuid'])) {
        c.fail(409, 'This token is in use by ${resource['name']}.');
      }
    }
    c.store.integrationTokens.remove(row);
    c.store.dnsZones.removeWhere((zone) => zone['_token'] == row);
    return {'message': 'Integration token deleted.'};
  });
  api.post('$path/{uuid}/sync-zones', (c) {
    final row = find(c);
    if (row['provider'] != 'cloudflare') {
      c.fail(422, 'Only Cloudflare tokens have DNS zones.');
    }
    (row['metadata']! as Row)['zones_synced_at'] = isoStamp(DateTime.now());
    return {'zones_count': zones(c, row).length};
  });
}

void _cloudTokens(Api api) {
  const path = '/cloud-tokens';
  Row json(Ctx c, Row row) => {
    ...clean(row, hide: ['id', if (!c.sensitive) 'token']),
    'servers_count': c.store.servers.where((server) => server['cloud_provider_token_id'] == row['id']).length,
  };
  Row find(Ctx c) => c.store.find(c.store.cloudTokens, c.p('uuid')) ?? c.fail(404, 'Cloud provider token not found.');
  api.get(path, (c) => [for (final row in c.store.cloudTokens) json(c, row)]);
  api.get('$path/{uuid}', (c) => json(c, find(c)));
  api.post(path, (c) {
    c.requireJson();
    const rules = {
      'provider': 'required|string|in:hetzner,digitalocean,vultr,hostinger',
      'token': 'required|string',
      'name': 'required|string|max:255',
    };
    validate(c.body, rules, allowed: rules.keys);
    // A token with this text is refused, to show how that looks.
    if (c.body['token'] == 'invalid') {
      c.fail(400, 'Invalid ${c.body['provider']} token. Please check your API token.');
    }
    final row = <String, Object?>{...c.store.base(), ...c.body, 'team_id': c.store.team['id']};
    c.store.cloudTokens.add(row);
    return c.json({'uuid': row['uuid']}, 201);
  });
  api.patch('$path/{uuid}', (c) {
    c.requireJson();
    validate(c.body, {'name': 'required|string|max:255'}, allowed: ['name']);
    final row = find(c);
    row['name'] = c.body['name'];
    c.store.touch(row);
    return {'uuid': row['uuid']};
  });
  api.delete('$path/{uuid}', (c) {
    final row = find(c);
    if (c.store.servers.any((server) => server['cloud_provider_token_id'] == row['id'])) {
      c.fail(
        400,
        'Cannot delete token that is used by servers, or by a server delete that is still running. Try again when the delete is done.',
      );
    }
    c.store.cloudTokens.remove(row);
    return {'message': 'Cloud provider token deleted.'};
  });
  api.post('$path/{uuid}/validate', (c) {
    find(c);
    return {'valid': true, 'message': 'Token is valid.'};
  });
}

void _cloudInitScripts(Api api) {
  const path = '/cloud-init-scripts';
  Row json(Ctx c, Row row) => clean(row, hide: ['id', 'team_id', if (!c.sensitive) 'script']);
  Row find(Ctx c) => c.store.find(c.store.cloudInitScripts, c.p('uuid')) ?? c.fail(404, 'Cloud-init script not found.');
  void checkScript(Ctx c) {
    if (c.has('script') && !'${c.body['script']}'.startsWith('#')) {
      throw ApiError.invalid({
        'script': ['The script must be valid cloud-init YAML or a script that starts with #!.'],
      });
    }
  }

  api.get(path, (c) => [for (final row in c.store.cloudInitScripts.reversed) json(c, row)]);
  api.get('$path/{uuid}', (c) => json(c, find(c)));
  api.post(path, (c) {
    c.requireJson();
    const rules = {'name': 'required|string|max:255', 'script': 'required|string'};
    validate(c.body, rules, allowed: rules.keys);
    checkScript(c);
    final row = <String, Object?>{...c.store.base(), ...c.body, 'team_id': c.store.team['id']};
    c.store.cloudInitScripts.add(row);
    return c.json(json(c, row), 201);
  });
  api.patch('$path/{uuid}', (c) {
    c.requireJson();
    final row = find(c);
    const rules = {'name': 'string|max:255', 'script': 'string'};
    validate(c.body, rules, allowed: rules.keys);
    checkScript(c);
    row.addAll(c.body);
    c.store.touch(row);
    return json(c, row);
  });
  api.delete('$path/{uuid}', (c) {
    c.store.cloudInitScripts.remove(find(c));
    return {'message': 'Cloud-init script deleted.'};
  });
}
