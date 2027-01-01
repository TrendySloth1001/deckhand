import '../../core/api.dart';
import '../../core/store.dart';
import '../../core/validate.dart';
import '../../data/factories.dart';
import '../lookup.dart';

const _names = ['API_KEY', 'DATABASE_URL', 'SESSION_SECRET', 'WEBHOOK_TOKEN'];

/// Variables that come from a secret manager.
void registerSecretManager(Api api) {
  const path = '/{resource_type}/{uuid}/secret-manager';
  Row resourceOf(Ctx c) => findResource(c, Kind.of(c.p('resource_type')));
  Row linkOf(Ctx c, Row resource) =>
      resource['_secretManager'] as Row? ?? c.fail(404, 'The resource has no secret manager source.');
  Row reference(Ctx c, Row resource, String key) => newEnv(c.store, resource, key: key, value: '{{vault.$key}}');

  api.get(path, (c) {
    final link = resourceOf(c)['_secretManager'] as Row?;
    return {
      'linked': link != null,
      'integration_token_uuid': link?['integration_token_uuid'],
      'provider': link?['provider'],
      'settings': link?['settings'],
      'available_tokens': [
        for (final token in c.store.integrationTokens)
          if ((token['capabilities']! as List).contains('secrets'))
            {'uuid': token['uuid'], 'name': token['name'], 'provider': token['provider']},
      ],
    };
  });
  api.patch(path, (c) {
    final resource = resourceOf(c);
    c.requireJson();
    final token = c.store.integrationTokens
        .where(
          (row) =>
              row['uuid'] == c.body['integration_token_uuid'] && (row['capabilities']! as List).contains('secrets'),
        )
        .firstOrNull;
    if (token == null) {
      c.fail(404, 'Secret manager integration token not found.');
    }
    validate(c.body, {'settings': 'array'}, allowed: ['integration_token_uuid', 'settings']);
    return resource['_secretManager'] = <String, Object?>{
      'integration_token_uuid': token['uuid'],
      'provider': token['provider'],
      'settings': c.body['settings'] ?? <String, Object?>{},
    };
  });
  api.delete(path, (c) {
    final resource = resourceOf(c);
    linkOf(c, resource);
    resource['_secretManager'] = null;
    return {
      'message':
          'Secret manager source removed. Existing {{vault.*}} variables fail the next deployment until they are removed.',
    };
  });
  api.get('$path/keys', (c) {
    linkOf(c, resourceOf(c));
    return {'keys': _names};
  });
  api.post('$path/references', (c) {
    final resource = resourceOf(c);
    linkOf(c, resource);
    c.requireJson();
    validate(c.body, {'key': 'required|string|max:255'}, allowed: ['key']);
    final key = '${c.body['key']}';
    if (!_names.contains(key)) {
      throw ApiError.invalid({
        'key': ['$key is not a key of the secret manager source.'],
      });
    }
    (resource['_envs']! as List<Row>)
      ..removeWhere((row) => row['key'] == key)
      ..add(reference(c, resource, key));
    return c.json({'key': key, 'value': '{{vault.$key}}'}, 201);
  });
  api.post('$path/import', (c) {
    final resource = resourceOf(c);
    linkOf(c, resource);
    final envs = resource['_envs']! as List<Row>;
    final taken = {for (final row in envs) row['key']};
    final added = _names.where((key) => !taken.contains(key)).toList();
    envs.addAll([for (final key in added) reference(c, resource, key)]);
    return {'imported': added, 'skipped': _names.where(taken.contains).toList()};
  });
}
