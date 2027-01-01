import '../../core/api.dart';
import '../../core/serialize.dart';
import '../../core/store.dart';
import '../../core/validate.dart';
import '../../data/factories.dart';
import '../lookup.dart';

const _rules = {
  'key': 'required|string|max:255|env_key',
  'value': 'string|nullable',
  'is_literal': 'boolean',
  'is_multiline': 'boolean',
  'is_shown_once': 'boolean',
  'comment': 'string|nullable|max:256',
};
const _applicationRules = {..._rules, 'is_preview': 'boolean', 'is_runtime': 'boolean', 'is_buildtime': 'boolean'};

/// The variables of applications, databases and services.
void registerEnvs(Api api) {
  for (final kind in Kind.values) {
    final isApplication = kind == Kind.application;
    final rules = isApplication ? _applicationRules : _rules;
    final path = '/${kind.path}/{uuid}/envs';

    List<Row> listOf(Row resource, Object? preview) =>
        (isApplication && preview == true ? resource['_previewEnvs'] : resource['_envs'])! as List<Row>;
    Row? findKey(Row resource, Map<String, Object?> item) =>
        listOf(resource, item['is_preview']).where((row) => row['key'] == _key(item['key'])).firstOrNull;
    // Applications refuse unknown fields; databases and services ignore them.
    void check(Map<String, Object?> item, {bool strict = true}) =>
        validate(item, rules, allowed: isApplication && strict ? rules.keys : null);
    Row create(Ctx c, Row resource, Map<String, Object?> item) {
      final env = newEnv(
        c.store,
        resource,
        key: _key(item['key']),
        value: item['value'],
        preview: isApplication && item['is_preview'] == true,
        literal: item['is_literal'] == true,
        multiline: item['is_multiline'] == true,
        shownOnce: item['is_shown_once'] == true,
        runtime: !isApplication || item['is_runtime'] != false,
        buildtime: !isApplication || item['is_buildtime'] != false,
        comment: item['comment'] as String?,
      );
      listOf(resource, item['is_preview']).add(env);
      return env;
    }

    void change(Ctx c, Row env, Map<String, Object?> item) {
      for (final field in rules.keys) {
        if (field != 'key' && field != 'is_preview' && item.containsKey(field)) {
          env[field] = item[field];
        }
      }
      env['real_value'] = env['value'];
      env['is_shared'] = '${env['value']}'.startsWith('{{');
      c.store.touch(env);
    }

    api.get(path, (c) {
      final resource = findResource(c, kind);
      return [
        for (final env in resource['_envs']! as List<Row>) envJson(c, env),
        if (isApplication)
          for (final env in resource['_previewEnvs']! as List<Row>) envJson(c, env),
      ];
    });
    api.post(path, (c) {
      final resource = findResource(c, kind);
      check(c.body);
      if (findKey(resource, c.body) != null) _exists(c);
      final env = create(c, resource, c.body);
      c.audit('api.${kind.name}.env_created', type: kind.name, resource: resource);
      // An application answers with the uuid only, the others with the variable.
      return c.json(isApplication ? {'uuid': env['uuid']} : envJson(c, env), 201);
    });
    api.patch(path, (c) {
      if (isApplication) c.requireJson();
      final resource = findResource(c, kind);
      check(c.body);
      final env = findKey(resource, c.body) ?? c.fail(404, 'Environment variable not found.');
      change(c, env, c.body);
      c.audit('api.${kind.name}.env_updated', type: kind.name, resource: resource);
      return c.json(envJson(c, env), 201);
    });
    api.patch('$path/bulk', (c) {
      if (isApplication) c.requireJson();
      final resource = findResource(c, kind);
      final data = c.body['data'];
      if (data is! List || data.isEmpty) c.fail(400, 'Bulk data is required.');
      final result = <Row>[];
      for (final item in data.cast<Map<String, Object?>>()) {
        check(item, strict: false);
        final env = findKey(resource, item);
        if (env != null) change(c, env, item);
        result.add(envJson(c, env ?? create(c, resource, item)));
      }
      c.audit('api.${kind.name}.env_bulk_upserted', type: kind.name, resource: resource);
      return c.json(result, 201);
    });
    api.delete('$path/{env_uuid}', (c) {
      final resource = findResource(c, kind);
      for (final preview in [false, true]) {
        final list = listOf(resource, preview);
        final env = c.store.find(list, c.p('env_uuid'));
        if (env == null) continue;
        list.remove(env);
        c.audit('api.${kind.name}.env_deleted', type: kind.name, resource: resource);
        return {'message': 'Environment variable deleted.'};
      }
      c.fail(404, 'Environment variable not found.');
    });
  }
  _registerScopes(api);
}

String _key(Object? key) => '$key'.trim().replaceAll(' ', '_');

Never _exists(Ctx c) => c.fail(409, 'Environment variable already exists. Use PATCH request to update it.');

/// Shared variables of the team, a project, an environment and a server. They have a
/// numeric id and no uuid.
void _registerScopes(Api api) {
  void scope(String path, String type, Object? Function(Ctx c) idOf) {
    List<Row> all(Ctx c, Object? id) => [
      for (final row in c.store.sharedEnvs)
        if (row['type'] == type && row['_scope'] == id) row,
    ];
    Row json(Ctx c, Row row) => clean(row, hide: [if (!c.sensitive || row['is_shown_once'] == true) 'value']);
    Row find(Ctx c) =>
        all(c, idOf(c)).where((row) => '${row['id']}' == c.p('env_id')).firstOrNull ??
        c.fail(404, 'Environment variable not found.');

    api.get('$path/envs', (c) {
      final id = idOf(c);
      return [for (final row in all(c, id)) json(c, row)];
    });
    api.post('$path/envs', (c) {
      final id = idOf(c);
      c.requireJson();
      validate(c.body, _rules, allowed: _rules.keys);
      final key = _key(c.body['key']);
      if (all(c, id).any((row) => row['key'] == key)) _exists(c);
      final row = newSharedEnv(
        c.store,
        type: type,
        scopeId: id,
        key: key,
        value: c.body['value'],
        literal: c.boolean('is_literal'),
        multiline: c.boolean('is_multiline'),
        shownOnce: c.boolean('is_shown_once'),
        comment: c.body['comment'] as String?,
      );
      c.store.sharedEnvs.add(row);
      c.audit('api.shared_env.created', name: key);
      return c.json({'id': row['id']}, 201);
    });
    api.patch('$path/envs/{env_id}', (c) {
      final row = find(c);
      c.requireJson();
      validate(c.body, {..._rules, 'key': 'string|max:255|env_key'}, allowed: _rules.keys);
      if (c.has('key') && all(c, row['_scope']).any((other) => other != row && other['key'] == _key(c.body['key']))) {
        c.fail(409, 'Environment variable already exists with this key.');
      }
      row.addAll(c.body);
      c.store.touch(row);
      c.audit('api.shared_env.updated', name: '${row['key']}');
      return json(c, row);
    });
    api.delete('$path/envs/{env_id}', (c) {
      final row = find(c);
      c.store.sharedEnvs.remove(row);
      c.audit('api.shared_env.deleted', name: '${row['key']}');
      return {'message': 'Environment variable deleted.'};
    });
  }

  scope('/team', 'team', (_) => null);
  scope('/projects/{uuid}', 'project', (c) => findProject(c)['id']);
  scope(
    '/projects/{uuid}/environments/{environment_name_or_uuid}',
    'environment',
    (c) => findEnvironment(c, findProject(c))['id'],
  );
  scope('/servers/{uuid}', 'server', (c) => findServer(c)['id']);
}
