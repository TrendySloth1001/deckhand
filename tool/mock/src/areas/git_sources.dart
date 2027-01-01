import '../core/api.dart';
import '../core/serialize.dart';
import '../core/store.dart';
import '../core/validate.dart';

/// GitHub, GitLab and Gitea apps. The paths take the numeric id, not the uuid.
void registerGitSources(Api api) {
  _github(api);
  _gitlab(api);
  api.get(
    '/gitea-apps',
    (c) => [
      for (final row in c.store.giteaApps)
        {
          ...clean(
            row,
            hide: [
              if (!c.sensitive) ...['client_secret', 'access_token', 'refresh_token', 'webhook_secret'],
            ],
          ),
          'is_connected': row['access_token'] != null,
        },
    ],
  );
}

const _shared = {
  'name': 'string|max:255',
  'api_url': 'nullable|string|url',
  'html_url': 'string|url',
  'custom_user': 'nullable|string|max:255',
  'custom_port': 'nullable|integer|min:1|max:65535',
  'is_system_wide': 'boolean',
};

/// Only the known fields; a PATCH ignores the others.
Row _known(Ctx c, Iterable<String> fields) => {
  for (final field in fields)
    if (c.has(field)) field: c.body[field],
};

void _checkUnused(Ctx c, Row source, String label, String model) {
  final count = c.store.applications
      .where((app) => app['source_type'] == model && app['source_id'] == source['id'])
      .length;
  if (count > 0) {
    c.fail(409, 'This $label app is being used by $count application(s). Please delete all applications first.');
  }
}

int _nextId(List<Row> rows) =>
    rows.fold(0, (highest, row) {
      final id = row['id']! as int;
      return id > highest ? id : highest;
    }) +
    1;

void _github(Api api) {
  const secrets = ['client_secret', 'webhook_secret'];
  const rules = {
    ..._shared,
    'organization': 'nullable|string|max:255',
    'app_id': 'integer',
    'installation_id': 'integer',
    'client_id': 'string|max:255',
    'client_secret': 'string',
    'webhook_secret': 'string',
    'private_key_uuid': 'string',
  };
  const path = '/github-apps';
  Row find(Ctx c) =>
      c.store.githubApps.where((row) => '${row['id']}' == c.p('github_app_id')).firstOrNull ??
      c.fail(404, 'GitHub app not found.');
  Object? keyId(Ctx c, String end) =>
      (c.store.find(c.store.keys, c.body['private_key_uuid'] as String?) ??
      c.fail(404, 'Private key not found or does not belong to your team$end'))['id'];
  api.get(path, (c) => [for (final row in c.store.githubApps) clean(row, hide: c.sensitive ? const [] : secrets)]);
  api.post(path, (c) {
    c.requireJson();
    validate(c.body, {
      for (final MapEntry(:key, :value) in rules.entries)
        key: _shared.containsKey(key) && key != 'name' && key != 'html_url' || key == 'organization'
            ? value
            : 'required|$value',
    }, allowed: rules.keys);
    final row = <String, Object?>{
      ...c.store.base(),
      'id': _nextId(c.store.githubApps),
      'organization': null,
      'api_url': 'https://api.github.example.com',
      'custom_user': 'git',
      'custom_port': 22,
      'is_system_wide': false,
      'is_public': false,
      'team_id': c.store.team['id'],
      'type': 'github',
      'private_key_id': keyId(c, '.'),
      ..._known(c, rules.keys.where((field) => field != 'private_key_uuid')),
    };
    c.store.githubApps.add(row);
    // The secrets are not in this answer, whatever the token may read.
    return c.json(clean(row, hide: secrets), 201);
  });
  api.patch('$path/{github_app_id}', (c) {
    final row = find(c);
    validate(_known(c, rules.keys), rules);
    final key = c.filled('private_key_uuid') ? keyId(c, '') : null;
    row.addAll(_known(c, rules.keys.where((field) => field != 'private_key_uuid')));
    if (key != null) row['private_key_id'] = key;
    // As in Coolify: a new web address without an API address makes a new one.
    if (c.filled('html_url') && !c.filled('api_url')) row['api_url'] = '${row['html_url']}/api/v3';
    c.store.touch(row);
    return {'message': 'GitHub app updated successfully', 'data': clean(row, hide: secrets)};
  });
  api.delete('$path/{github_app_id}', (c) {
    final row = find(c);
    _checkUnused(c, row, 'GitHub', r'App\Models\GithubApp');
    c.store.githubApps.remove(row);
    return {'message': 'GitHub app deleted successfully'};
  });

  const names = [
    'checkout-api',
    'newsletter',
    'stock-importer',
    'storefront',
    'transactional-messages-gateway-with-retries-and-delivery-reports',
  ];
  api.get('$path/{github_app_id}/repositories', (c) {
    find(c);
    return {
      'repositories': [
        for (final (index, name) in names.indexed)
          {
            'id': 5000 + index,
            'name': name,
            'full_name': 'acme-example/$name',
            'private': index != 3,
            'html_url': 'https://git.example.com/acme-example/$name',
            'description': null,
            'default_branch': 'main',
            'owner': {'login': 'acme-example', 'type': 'Organization'},
            'updated_at': '2026-12-20T10:00:00Z',
          },
      ],
    };
  });
  api.get('$path/{github_app_id}/repositories/{owner}/{repo}/branches', (c) {
    find(c);
    final name = RegExp(r'^[A-Za-z0-9_.-]+$');
    final errors = {
      for (final field in ['owner', 'repo'])
        if (!name.hasMatch(c.p(field))) field: ['The $field is invalid.'],
    };
    if (errors.isNotEmpty) throw ApiError.invalid(errors);
    if (!names.contains(c.p('repo'))) {
      throw ApiError(404, {'message': 'Error loading branches from GitHub.', 'error': 'Not Found'});
    }
    return {
      'branches': [
        for (final branch in ['main', 'develop', 'feature/new-checkout'])
          {
            'name': branch,
            'commit': {
              'sha': '3f9c2ab7d1e04856b9a7c0d2e4f6183b5a7c9e01',
              'url': 'https://git.example.com/commits/3f9c2ab',
            },
            'protected': branch == 'main',
          },
      ],
    };
  });
}

void _gitlab(Api api) {
  const secrets = ['client_secret', 'webhook_token', 'access_token', 'refresh_token'];
  const rules = {
    ..._shared,
    'group_name': 'nullable|string|max:255',
    'client_id': 'nullable|string|max:255',
    'client_secret': 'nullable|string',
    'webhook_token': 'nullable|string',
    'redirect_uri': 'nullable|url',
  };
  const path = '/gitlab-apps';
  Row json(Ctx c, Row row) => clean(row, hide: c.sensitive ? const [] : secrets);
  Row find(Ctx c) =>
      c.store.gitlabApps.where((row) => '${row['id']}' == c.p('gitlab_app_id')).firstOrNull ??
      c.fail(404, 'GitLab app not found.');
  void fixUrls(Ctx c, Row row) {
    row['html_url'] = '${row['html_url']}'.replaceAll(RegExp(r'/+$'), '');
    if (c.has('html_url') && !c.filled('api_url')) {
      row['api_url'] = '${row['html_url']}/api/v4';
    }
  }

  api.get(path, (c) => [for (final row in c.store.gitlabApps) json(c, row)]);
  api.post(path, (c) {
    c.requireJson();
    validate(c.body, {
      ...rules,
      'name': 'required|string|max:255',
      'html_url': 'required|string|url',
    }, allowed: rules.keys);
    final row = <String, Object?>{
      ...c.store.base(),
      'id': _nextId(c.store.gitlabApps),
      'custom_user': 'git',
      'custom_port': 22,
      'group_name': null,
      'client_id': null,
      'client_secret': null,
      'webhook_token': 'FAKE-${c.store.newUuid()}',
      'access_token': null,
      'refresh_token': null,
      'redirect_uri': null,
      'is_system_wide': false,
      'is_public': false,
      'team_id': c.store.team['id'],
      ..._known(c, rules.keys),
    };
    fixUrls(c, row);
    c.store.gitlabApps.add(row);
    return c.json(json(c, row), 201);
  });
  api.patch('$path/{gitlab_app_id}', (c) {
    final row = find(c);
    validate(_known(c, rules.keys), rules);
    row.addAll(_known(c, rules.keys));
    fixUrls(c, row);
    c.store.touch(row);
    return {'message': 'GitLab app updated successfully', 'data': json(c, row)};
  });
  api.delete('$path/{gitlab_app_id}', (c) {
    final row = find(c);
    _checkUnused(c, row, 'GitLab', r'App\Models\GitlabApp');
    c.store.gitlabApps.remove(row);
    return {'message': 'GitLab app deleted successfully'};
  });
}
