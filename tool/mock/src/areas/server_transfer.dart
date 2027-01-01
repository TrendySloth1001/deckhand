import '../core/api.dart';
import '../core/store.dart';
import '../core/validate.dart';
import '../data/factories.dart';
import 'lookup.dart';
import 'servers.dart';

/// Moving a server to another Coolify. Thin: nothing leaves this pretend server.
void registerServerTransfer(Api api) {
  api.get('/servers/import/check', (c) {
    final query = c.request.url.queryParameters;
    validate(query, {
      'server_uuid': 'required|string',
      'ip': 'required|string',
      'port': 'nullable|integer|min:1|max:65535',
      'schema_version': 'nullable|integer',
    });
    final exists = c.store.find(c.store.servers, query['server_uuid']) != null;
    Row check(String label, String? problem) => {'label': label, 'ok': problem == null, 'message': problem};
    final checks = [
      check('the transfer bundle version is supported', null),
      check(
        'the server is not on this instance yet',
        exists ? 'This instance already has a server with this UUID.' : null,
      ),
      check('the target can reach the SSH port of the server (${query['ip']}:${query['port'] ?? 22})', null),
    ];
    return c.json({
      'message': exists ? checks[1]['message'] : 'This instance can import the server.',
      'checks': checks,
      'missing_system_sources': {'github': <String>[], 'gitlab': <String>[]},
    }, exists ? 422 : 200);
  });
  api.post('/servers/import', (c) {
    c.requireJson();
    const rules = {
      'bundle': 'required|array',
      'dry_run': 'boolean|nullable',
      'preserve_uuids': 'boolean|nullable',
      'adopt_mode': 'boolean|nullable',
    };
    validate(c.body, {...rules, if (c.body['bundle'] is Map) 'bundle': 'required'}, allowed: rules.keys);
    final bundle = c.body['bundle'];
    final data = bundle is Map ? bundle['server'] : null;
    if (data is! Map) c.fail(422, 'The transfer bundle has no server.');
    final dryRun = c.boolean('dry_run');
    final uuid = '${data['uuid'] ?? c.store.newUuid()}';
    if (!dryRun) {
      addServer(
        c.store,
        newServer(
          c.store,
          uuid: uuid,
          name: '${data['name'] ?? 'imported-server'}',
          ip: '${data['ip'] ?? '192.0.2.200'}',
          privateKeyId: c.store.keys.first['id'],
        ),
      );
    }
    return c.json({
      'dry_run': dryRun,
      'server_uuid': uuid,
      'message': dryRun ? 'The bundle can be imported.' : 'Server imported.',
    }, dryRun ? 200 : 201);
  });
  api.get('/servers/{uuid}/transfer', (c) {
    final server = findServer(c);
    final migration = server['_migration'] as Row?;
    return {
      'server_uuid': server['uuid'],
      'transfer': server['_transfer'],
      'migration': migration == null
          ? null
          : ({...migration}..removeWhere((key, _) => !c.token.can('write') && (key == 'log' || key == 'error'))),
    };
  });
  api.post('/servers/{uuid}/transfer/complete', (c) {
    final server = findServer(c);
    const rules = {'export_id': 'string|nullable', 'target_instance_url': 'string|nullable'};
    validate(c.body, rules);
    final transfer = server['_transfer']! as Row;
    transfer.addAll({
      'status': 'transferred',
      'export_id': c.body['export_id'],
      'transferred_at': isoStamp(DateTime.now()),
      'target_instance_url': c.body['target_instance_url'],
    });
    return {'server_uuid': server['uuid'], 'message': 'Server marked as transferred.', 'transfer': transfer};
  });
  api.post('/servers/{uuid}/migrate', (c) {
    if (!c.sensitive) {
      c.fail(403, 'Migrating a server requires a token with read:sensitive (or root) ability and the owner team role.');
    }
    final server = findServer(c);
    c.requireJson();
    const rules = {'target_url': 'required|string|url', 'target_token': 'required|string'};
    validate(c.body, rules, allowed: rules.keys);
    final migration = server['_migration'] = <String, Object?>{
      'status': 'running',
      'target_url': c.body['target_url'],
      'started_at': isoStamp(DateTime.now()),
      'finished_at': null,
      'log': <String>['Checking the target instance.'],
      'error': null,
    };
    // There is no other Coolify to talk to, so it always ends here. With "lost" in the address it ends without a result.
    final lost = '${c.body['target_url']}'.contains('lost');
    c.store.after(
      const Duration(seconds: 5),
      () => migration.addAll({
        'status': lost ? 'unknown' : 'failed',
        'finished_at': isoStamp(DateTime.now()),
        'error': lost ? null : 'The target instance does not answer.',
      }),
    );
    return c.json({
      'server_uuid': server['uuid'],
      'migration': {...migration},
      'message': 'Transfer started. Follow it with GET /api/v1/servers/${server['uuid']}/transfer.',
    }, 202);
  });
}
