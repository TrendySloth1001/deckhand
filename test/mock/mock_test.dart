import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/mock/mock_coolify.dart';
import 'client.dart';
import 'requests.dart';

/// Deployments take about a quarter of a second instead of twelve.
Future<MockCoolify> _start() async {
  final mock = await MockCoolify.start(speed: 50);
  addTearDown(mock.stop);
  return mock;
}

Map<String, Object?> _object(Answer answer) => answer.body! as Map<String, Object?>;
List<Object?> _list(Answer answer) => answer.body! as List<Object?>;

List<(String, String)> _routes() => [
  for (final line in File('tool/mock/routes.txt').readAsLinesSync())
    if (line.isNotEmpty && !line.startsWith('#'))
      (line.split(' ').first, line.split(' ').last.replaceFirst('/api/v1', '')),
];

/// Old GET forms of actions, which the real API answers with 405.
bool _needsPost(String method, String path) =>
    method == 'GET' &&
    (path == '/deploy' ||
        path == '/disable' ||
        path == '/servers/{uuid}/validate' ||
        RegExp(r'/(start|stop|restart)$').hasMatch(path));

void main() {
  group('Every route', () {
    for (final (method, path) in _routes()) {
      test('$method $path', () async {
        final mock = await _start();
        final sentinel = path == '/sentinel/push';
        final client = Client(mock, sentinel ? 'FAKE-sentinel-${id('servermain')}' : MockCoolify.rootToken);
        final found = sentinel ? const <String, String>{} : await prepare(client, method, path);
        final url = path.replaceAllMapped(
          RegExp(r'\{(\w+)\}'),
          (m) => Uri.encodeComponent(found[m[1]] ?? parameter(path, m[1]!)),
        );
        final raw = rawBodyOf(path);
        final answer = await client.call(
          method,
          '$url${queryOf(method, path)}',
          body: raw == null ? bodyOf(method, path) : null,
          raw: raw,
          type: raw == null ? 'application/json' : multipartType,
        );
        if (_needsPost(method, path)) {
          expect(answer.status, 405);
          expect(answer.headers.value('allow'), 'POST');
        } else {
          expect(answer.status, inInclusiveRange(200, 299), reason: '${answer.body}');
        }
      });
    }

    test('the secret manager works for databases and services', () async {
      final client = Client(await _start());
      for (final resource in ['databases/${id('dbshoppostgres')}', 'services/${id('servicewiki')}']) {
        final path = '/$resource/secret-manager';
        expect(_object(await client.get(path))['linked'], false);
        expect((await client.get('$path/keys')).status, 404);
        await client.patch(path, {'integration_token_uuid': id('integrationsecrets')});
        expect(_object(await client.get(path))['linked'], true);
        expect((await client.get('$path/keys')).status, 200);
      }
    });

    test('an unknown path is not one of them', () async {
      final answer = await Client(await _start()).get('/nothing');
      expect(answer.status, 404);
      expect(_object(answer)['docs'], isNotNull);
    });
  });

  group('Tokens', () {
    test('every route but the open ones needs a token', () async {
      final mock = await _start();
      const open = {'/api/health', '/health', '/api/feedback', '/sentinel/push'};
      for (final (method, path) in _routes()) {
        if (open.contains(path)) continue;
        final url = path.replaceAll('{resource_type}', 'applications').replaceAll(RegExp(r'\{\w+\}'), '1');
        for (final token in [null, '9|wrong']) {
          final answer = await Client(mock, token).call(method, url);
          expect(answer.status, 401, reason: '$method $path');
          expect(answer.body, {'message': 'Unauthenticated.'});
        }
      }
      expect((await Client(mock, null).get('/health')).body, 'OK');
    });

    test('reading does not allow changes', () async {
      final read = Client(await _start(), MockCoolify.readToken);
      expect((await read.get('/applications')).status, 200);
      final write = await read.patch('/applications/${id('appstorefront')}', {'name': 'x-y-z'});
      expect(write.status, 403);
      expect(write.body, {'message': 'Missing required permissions: write'});
      final deploy = await read.post('/deploy', {'uuid': id('appstorefront')});
      expect(deploy.status, 403);
      expect(deploy.body, {'message': 'Missing required permissions: deploy'});
    });

    test('secrets are only for tokens that may read them', () async {
      final mock = await _start();
      final root = Client(mock);
      final other = Client(mock, MockCoolify.deployToken);
      final hidden = {
        '/applications/${id('appimporter')}': 'dockerfile',
        '/databases/${id('dbshoppostgres')}': 'postgres_password',
        '/services/${id('servicewiki')}': 'docker_compose_raw',
        '/security/keys/${id('keymain')}': 'private_key',
        '/s3-storages/${id('storagebackups')}': 'secret',
        '/cloud-tokens/${id('cloudtokenvultr')}': 'token',
        '/servers/${id('servermain')}/proxy': 'configuration',
        '/servers/${id('servermain')}/sentinel': 'sentinel_token',
        '/notifications/telegram': 'telegram_token',
        '/settings/email': 'smtp_password',
        '/deployments/${id('deployfinished')}': 'logs',
      };
      for (final MapEntry(key: path, value: field) in hidden.entries) {
        expect(_object(await root.get(path))[field], isNotNull, reason: '$path $field');
        expect(_object(await other.get(path)).containsKey(field), isFalse, reason: '$path $field');
      }
      final logs = await other.get('/applications/${id('appstorefront')}/logs');
      expect(logs.status, 403);
    });

    test('a variable that is shown once has no value for anybody', () async {
      final client = Client(await _start());
      final envs = _list(await client.get('/applications/${id('appstorefront')}/envs')).cast<Map<String, Object?>>();
      final once = envs.singleWhere((env) => env['key'] == 'PAYMENT_SECRET');
      expect(once['is_shown_once'], true);
      expect(once.containsKey('value'), isFalse);
      expect(envs.where((env) => env['is_preview'] == true), hasLength(2));
      expect(envs.where((env) => env['is_multiline'] == true).single['value'], contains('\n'));
    });

    test('nothing internal leaves the server', () async {
      final client = Client(await _start());
      void check(Object? value, String path) {
        if (value is List) {
          for (final item in value) {
            check(item, path);
          }
        } else if (value is Map) {
          value.forEach((key, item) {
            expect('$key', isNot(startsWith('_')), reason: path);
            check(item, path);
          });
        }
      }

      for (final (method, path) in _routes()) {
        if (method != 'GET' || _needsPost(method, path)) continue;
        final found = await prepare(client, method, path);
        final url = path.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => found[m[1]] ?? parameter(path, m[1]!));
        check((await client.get('$url${queryOf(method, path)}')).body, path);
      }
    });
  });

  group('Wrong requests', () {
    test('an unknown uuid is a 404 with a message', () async {
      final client = Client(await _start());
      for (final path in [
        '/applications/nope',
        '/databases/nope',
        '/services/nope',
        '/servers/nope',
        '/projects/nope',
        '/deployments/nope',
        '/destinations/nope',
        '/security/keys/nope',
        '/s3-storages/nope',
        '/applications/nope/envs',
        '/servers/nope/proxy',
      ]) {
        final answer = await client.get(path);
        expect(answer.status, 404, reason: path);
        expect(_object(answer)['message'], isNot('Not found.'), reason: path);
      }
    });

    test('validation names the fields', () async {
      final client = Client(await _start());
      final missing = await client.post('/applications/public', {'name': 'something'});
      expect(missing.status, 422);
      expect(_object(missing)['message'], 'Validation failed.');
      expect(_object(missing)['errors'], containsPair('project_uuid', isList));
      final unknown = await client.patch('/servers/${id('servermain')}', {'colour': 'red'});
      expect(_object(unknown)['errors'], {
        'colour': ['This field is not allowed.'],
      });
      final empty = await client.call('POST', '/projects');
      expect(empty.status, 400);
      expect(_object(empty)['message'], 'Invalid request.');
    });

    test('a domain in use is a conflict', () async {
      final client = Client(await _start());
      final path = '/applications/${id('appcheckout')}';
      final body = {'domains': 'https://shop.example.com'};
      final answer = await client.patch(path, body);
      expect(answer.status, 409);
      expect(_object(answer)['conflicts'], hasLength(1));
      expect((await client.patch(path, {...body, 'force_domain_override': true})).status, 200);
    });

    test('a disabled API refuses requests', () async {
      final client = Client(await _start());
      await client.post('/disable');
      expect((await client.get('/applications')).status, 403);
    });
  });

  group('Changes', () {
    test('a new application can be read, changed and deleted', () async {
      final client = Client(await _start());
      final made = _object(
        await client.post('/applications/public', {
          'project_uuid': id('projectempty'),
          'server_uuid': id('servermain'),
          'environment_name': 'production',
          'git_repository': 'https://git.example.com/a/blog',
          'git_branch': 'main',
          'build_pack': 'static',
          'ports_exposes': '80',
        }),
      );
      final path = '/applications/${made['uuid']}';
      await client.patch(path, {'name': 'blog', 'is_auto_deploy_enabled': false});
      final app = _object(await client.get(path));
      expect((app['name'], app['build_pack'], app['status']), ('blog', 'static', 'exited'));
      expect((app['settings']! as Map)['is_auto_deploy_enabled'], false);
      await client.delete(path);
      expect((await client.get(path)).status, 404);
    });

    test('a clone does not share its variables with the original', () async {
      final client = Client(await _start());
      final path = '/applications/${id('appstorefront')}';
      final made = _object(await client.post('$path/clone', {'destination_uuid': id('destinationmain')}));
      final before = _list(await client.get('$path/envs')).length;
      await client.post('/applications/${made['uuid']}/envs', {'key': 'ONLY_COPY', 'value': '1'});
      expect(_list(await client.get('$path/envs')), hasLength(before));
      expect(_list(await client.get('/applications/${made['uuid']}/envs')), hasLength(before + 1));
    });

    test('servers do not share their state', () async {
      final one = Client(await _start());
      final two = Client(await _start());
      await one.post('/tags', {'name': 'only-here'});
      expect(_list(await one.get('/tags')), hasLength(_list(await two.get('/tags')).length + 1));
    });
  });

  group('Deployments', () {
    List<Map<String, Object?>> logsOf(Map<String, Object?> deployment) =>
        (jsonDecode('${deployment['logs'] ?? '[]'}') as List).cast();

    test('go from queued to finished while the logs grow', () async {
      final mock = await MockCoolify.start(speed: 8);
      addTearDown(mock.stop);
      final client = Client(mock);
      final answer = _object(await client.post('/deploy', {'uuid': id('appstorefront')}));
      final queued = (answer['deployments']! as List).single as Map;
      expect(queued['message'], 'Application storefront deployment queued.');
      final statuses = <Object?>{};
      final lengths = <int>{};
      final end = await client.until('/deployments/${queued['deployment_uuid']}', (body) {
        statuses.add(body['status']);
        lengths.add(logsOf(body).length);
        return body['finished_at'] != null;
      });
      expect(statuses.toList(), ['queued', 'in_progress', 'finished']);
      expect(lengths.length, greaterThan(3));
      expect(
        logsOf(end).first.keys,
        containsAll(['command', 'output', 'type', 'timestamp', 'hidden', 'batch', 'order']),
      );
      final list = _object(await client.get('/deployments/applications/${id('appstorefront')}?take=1'));
      expect(((list['deployments']! as List).single as Map)['deployment_uuid'], queued['deployment_uuid']);
    });

    test('of the newsletter always fail', () async {
      final client = Client(await _start());
      final made = _object(await client.post('/applications/${id('appnewsletter')}/start'));
      final end = await client.until('/deployments/${made['deployment_uuid']}', (body) => body['finished_at'] != null);
      expect(end['status'], 'failed');
      expect(logsOf(end).any((line) => line['type'] == 'stderr'), isTrue);
    });

    test('can be cancelled once', () async {
      final mock = await MockCoolify.start();
      addTearDown(mock.stop);
      final client = Client(mock);
      final made = _object(await client.post('/applications/${id('appstorefront')}/start'));
      final path = '/deployments/${made['deployment_uuid']}/cancel';
      expect(_object(await client.post(path))['status'], 'cancelled-by-user');
      expect((await client.post(path)).status, 400);
    });

    test('by tag answer with lists', () async {
      final client = Client(await _start());
      final answer = _object(await client.post('/deploy', {'tag': 'production'}));
      expect(answer['message'], hasLength(2));
      expect(answer['details'], hasLength(2));
    });
  });

  group('Containers', () {
    test('stop and start after a moment', () async {
      final client = Client(await _start());
      for (final path in ['/applications/${id('appstorefront')}', '/databases/${id('dbshopredis')}']) {
        await client.post('$path/stop');
        await client.until(path, (body) => '${body['status']}'.startsWith('exited'));
        await client.post('$path/start');
        await client.until(path, (body) => '${body['status']}'.startsWith('running'));
      }
      final wiki = '/services/${id('servicewiki')}';
      await client.post('$wiki/stop');
      await client.until(wiki, (body) => '${body['status']}'.startsWith('exited'));
    });

    test('write new log lines', () async {
      final client = Client(await _start());
      final path = '/applications/${id('appstorefront')}/logs?lines=3';
      final first = _object(await client.get(path))['logs'];
      expect('$first'.split('\n'), hasLength(3));
      await client.until(path, (body) => body['logs'] != first);
      expect((await client.get('/applications/${id('appnewsletter')}/logs')).status, 400);
    });
  });

  test('The made-up data has everything the app shows', () async {
    final client = Client(await _start());
    Future<List<Map<String, Object?>>> rows(String path) async => _list(await client.get(path)).cast();
    final apps = await rows('/applications');
    expect(apps, hasLength(9));
    expect(
      {for (final app in apps) app['build_pack']},
      {'nixpacks', 'dockerfile', 'dockerimage', 'dockercompose', 'static'},
    );
    final statuses = {for (final app in apps) app['status']};
    expect(statuses, containsAll(['running:healthy', 'running:unhealthy', 'running:unknown', 'exited']));
    expect(statuses.any((status) => '$status'.startsWith('restarting')), isTrue);
    expect(apps.any((app) => '${app['name']}'.length > 60), isTrue);
    expect(await rows('/servers'), hasLength(2));
    expect(await rows('/projects'), hasLength(5));
    expect(await rows('/databases'), hasLength(5));
    expect(await rows('/services'), hasLength(3));
    final audit = _object(await client.get('/audit-events?per_page=10&page=2'));
    expect(audit['total'], greaterThanOrEqualTo(60));
    expect(audit['data'], hasLength(10));
  });
}
