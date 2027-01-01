import '../../core/api.dart';
import '../../core/serialize.dart';
import '../../core/store.dart';
import '../../core/validate.dart';
import '../lookup.dart';

/// Move to another environment, migrate to another server, and clone.
void registerMoves(Api api) {
  for (final kind in Kind.values) {
    final path = '/${kind.path}/{uuid}';
    Row destination(Ctx c) =>
        c.store.find(c.store.destinations, c.body['destination_uuid'] as String?) ??
        c.fail(404, 'Destination not found.');

    api.post('$path/move', (c) {
      final resource = findResource(c, kind);
      c.requireJson();
      validate(c.body, {'environment_uuid': 'required|string'}, allowed: ['environment_uuid']);
      final environment =
          c.store.find(c.store.environments, c.body['environment_uuid'] as String?) ??
          c.fail(404, 'Environment not found.');
      if (environment['id'] == resource['environment_id']) {
        c.fail(400, '${kind.label} is already in this environment.');
      }
      resource['environment_id'] = environment['id'];
      c.store.touch(resource);
      c.audit('api.${kind.name}.moved', type: kind.name, resource: resource);
      return {
        'message': '${kind.label} moved successfully.',
        'uuid': resource['uuid'],
        'project_uuid': c.store.projectOf(resource)['uuid'],
        'environment_uuid': environment['uuid'],
      };
    });
    api.post('$path/migrate', (c) {
      final resource = findResource(c, kind);
      c.requireJson();
      validate(
        c.body,
        {'destination_uuid': 'required|string', 'migrate_volumes': 'boolean'},
        allowed: ['destination_uuid', 'migrate_volumes'],
      );
      final target = destination(c);
      if (target['id'] == resource['destination_id']) {
        c.fail(400, '${kind.label} is already on this destination.');
      }
      resource['destination_id'] = target['id'];
      if (kind == Kind.service) {
        resource['server_id'] = target['server_id'];
        for (final part in [...subApps(resource), ...subDatabases(resource)]) {
          part['status'] = 'exited';
        }
      } else {
        resource['status'] = 'exited';
      }
      c.store.touch(resource);
      c.audit('api.${kind.name}.migrated', type: kind.name, resource: resource);
      return {
        'message': '${kind.label} migrated successfully.',
        'uuid': resource['uuid'],
        'destination_uuid': target['uuid'],
      };
    });
    api.post('$path/clone', (c) {
      c.requireJson();
      validate(
        c.body,
        {'destination_uuid': 'required|string', 'name': 'string|min:3|max:255|name', 'clone_volumes': 'boolean'},
        allowed: ['destination_uuid', 'name', 'clone_volumes'],
      );
      final resource = findResource(c, kind);
      if (c.boolean('clone_volumes')) {
        c.requireDeploy(
          'Cloning volume data stops and starts the source resource, so it needs a token with the deploy permission.',
        );
      }
      final target = destination(c);
      final base = c.store.base();
      final copy = _copy(c.store, resource)
        ..addAll({
          ...base,
          'name': c.filled('name') ? c.body['name'] : '${resource['name']}-clone-${base['uuid']}',
          'destination_id': target['id'],
          '_tags': [...resource['_tags']! as List<Row>],
        });
      if (kind == Kind.service) {
        copy['server_id'] = target['server_id'];
      } else {
        copy['status'] = 'exited';
      }
      if (kind == Kind.application) {
        copy['fqdn'] = 'http://${copy['uuid']}.${c.store.serverOf(copy)['ip']}.sslip.example.com';
        copy['_previews'] = <Row>[];
      }
      kind.rows(c.store).add(copy);
      c.audit('api.${kind.name}.cloned', type: kind.name, resource: copy);
      return c.json({'uuid': copy['uuid'], 'message': '${kind.label} cloned.'}, 201);
    });
  }
}

/// Copies a resource with its parts; every part gets its own id and uuid.
Row _copy(Store store, Row row) => {
  for (final entry in row.entries)
    entry.key: switch (entry.value) {
      final List<Row> parts => <Row>[
        for (final part in parts)
          _copy(store, part)..addAll({
            ...store.base(),
            if (part.containsKey('status') && part.containsKey('service_id')) 'status': 'exited',
          }),
      ],
      final Row map => <String, Object?>{...map},
      final value => value,
    },
};
