import 'dart:convert';

import 'package:deckhand/core/api/api_client.dart';
import 'package:deckhand/core/ssh/ssh.dart';
import 'package:deckhand/core/ssh/ssh_commands.dart';
import 'package:deckhand/features/ask/data/answer.dart';
import 'package:deckhand/features/ask/data/checks.dart';
import 'package:flutter_test/flutter_test.dart';

final shop = 'shop'.padRight(24, '0'), money = 'money'.padRight(24, '0'), server = 'server'.padRight(24, '0');
final ofShop = 'dshop'.padRight(24, '0'), ofMoney = 'dmoney'.padRight(24, '0'), ofNobody = 'dnobody'.padRight(24, '0');

void main() {
  late List<String> paths, commands;
  late Map<String, Object?> answers;
  var ssh = const SshResult(0, '', '');

  setUp(() {
    paths = [];
    commands = [];
    Map<String, Object?> deployment(String? app) => {
      'deployment_url': ?(app == null ? null : '/project/p/environment/e/application/$app/deployment/d'),
      'status': 'failed',
      'application_name': 'x',
      'logs': jsonEncode([
        {
          'order': 1,
          'command': 'docker build --build-arg A=topsecretvalue1',
          'output': 'step one',
          'hidden': true,
          'type': 'stdout',
        },
        {
          'order': 2,
          'command': 'npm run build',
          'output': 'Missing script\nuses topsecretvalue1',
          'hidden': false,
          'type': 'stderr',
        },
      ]),
    };
    answers = {
      '/resources': [
        {'uuid': shop, 'name': 'Shop', 'type': 'application', 'status': 'running:healthy'},
        {'uuid': money, 'name': 'Money', 'type': 'application', 'status': 'running:healthy'},
      ],
      '/servers': [
        {'uuid': server, 'name': 'Main', 'is_reachable': true},
      ],
      '/applications/$shop': {
        'build_pack': 'nixpacks',
        'build_command': 'PASSWORD=abc123xyz make',
        'manual_webhook_secret_github': 'webhooksecret9',
        'some_new_field': 'surprise',
      },
      '/applications/$shop/envs': [
        {'key': 'API_TOKEN', 'value': 'topsecretvalue1'},
      ],
      '/applications/$shop/logs': {'logs': 'ready\nsaw topsecretvalue1\nsaw webhooksecret9\nfailed: x'},
      '/deployments/$ofShop': deployment(shop),
      '/deployments/$ofMoney': deployment(money),
      '/deployments/$ofNobody': deployment(null),
    };
  });

  AskChecks make({Set<String>? out}) => AskChecks(
    CheckAccess(
      get: (p, {query}) async {
        paths.add(p);
        final a = answers[p];
        if (a is Exception) throw a;
        if (a == null) throw const ApiException(ApiErrorKind.notFound, 'No such thing at secret.example.com');
        return a;
      },
      run: (s, c) async {
        commands.add(c);
        return ssh;
      },
    ),
    leftOut: out ?? {money},
  );

  Matcher refuses([String? words]) =>
      throwsA(isA<CheckException>().having((e) => e.message, 'message', contains(words ?? '')));

  test('the list has only reading in it', () {
    expect(
      [for (final t in checkTools) t['name']],
      [
        'list_resources',
        'resource_details',
        'recent_deployments',
        'deployment_log',
        'runtime_log',
        'variable_names',
        'container_states',
        'server_usage',
        'server_specs',
      ],
    );
  });

  test('anything else is refused before it reaches Coolify or a server', () async {
    final c = make();
    await expectLater(c.run('restart', {'resource_uuid': shop}), refuses('no such check'));
    await expectLater(c.run('runtime_log', {'resource_uuid': '../servers/$server'}), refuses());
    await expectLater(c.run('runtime_log', {'resource_uuid': '$shop/envs'}), refuses());
    await expectLater(c.run('runtime_log', {'resource_uuid': shop, 'command': 'rm'}), refuses());
    await expectLater(c.run('runtime_log', {}), refuses());
    await expectLater(c.run('runtime_log', null), refuses());
    await expectLater(c.run('server_usage', {'server_uuid': "x'; reboot; '"}), refuses());
    expect(paths, isEmpty);
    expect(commands, isEmpty);
    await expectLater(c.run('server_usage', {'server_uuid': shop}), refuses('no server'));
    expect(commands, isEmpty);
  });

  test('what is left out is never read, by any way', () async {
    final c = make();
    for (final name in ['resource_details', 'recent_deployments', 'runtime_log', 'variable_names']) {
      await expectLater(c.run(name, {'resource_uuid': money}), refuses('left this one out'));
    }
    await expectLater(c.run('deployment_log', {'deployment_uuid': ofMoney}), refuses('left this one out'));
    await expectLater(c.run('deployment_log', {'deployment_uuid': ofNobody}), refuses("isn't clear"));
    expect(paths.where((p) => p.contains(money)), isEmpty);
    expect((await c.run('list_resources', {})).text, allOf(contains('Shop'), isNot(contains('Money'))));
    ssh = SshResult(
      0,
      '/$money-1|running|0|false|3|2027-01-01T00:00:00Z|0001-01-01T00:00:00Z||0\n'
          '/$shop-1|exited|137|true|9|2027-01-01T00:00:00Z|2027-01-01T01:00:00Z|unhealthy|536870912\n'
          'junk|with|PASSWORD=x\n',
      '',
    );
    final s = await c.run('container_states', {'server_uuid': server});
    expect(s.lines, hasLength(1));
    expect(s.text, allOf(contains('killed for lack of memory'), contains('exit code 137'), isNot(contains(money))));
    expect(commands, [containerStatesCommand]);
  });

  test('logs lose the secrets that Coolify knows about', () async {
    final c = make();
    final log = await c.run('runtime_log', {'resource_uuid': shop});
    expect(log.lines, ['ready', 'saw [hidden]', 'saw [hidden]', 'failed: x']);
    final build = await c.run('deployment_log', {'deployment_uuid': ofShop});
    expect(build.text, allOf(contains('Missing script'), contains('step one'), contains('npm run build')));
    expect(build.text, allOf(isNot(contains('topsecret')), isNot(contains('build-arg'))));
  });

  test('no log is read when its secrets can not be looked up', () async {
    answers['/applications/$shop/envs'] = const ApiException(ApiErrorKind.server, 'x');
    await expectLater(make().run('runtime_log', {'resource_uuid': shop}), refuses("couldn't be looked up"));
    expect(paths.where((p) => p.endsWith('/logs')), isEmpty);
  });

  test('details have only known fields, and variables only names', () async {
    final c = make();
    final d = await c.run('resource_details', {'resource_uuid': shop});
    expect(d.text, allOf(contains('nixpacks'), isNot(contains('abc123xyz')), isNot(contains('surprise'))));
    expect(d.text, isNot(contains('webhook')));
    expect((await c.run('variable_names', {'resource_uuid': shop})).lines, ['API_TOKEN']);
  });

  test("an error doesn't repeat Coolify's words", () async {
    answers.remove('/applications/$shop/logs');
    await expectLater(
      make().run('runtime_log', {'resource_uuid': shop}),
      throwsA(isA<CheckException>().having((e) => e.message, 'message', isNot(contains('example.com')))),
    );
  });

  test('evidence is a line that was read, or it is dropped', () {
    const sources = [
      AskSource('S1', 'Log', ['one', 'two'], route: '/x'),
    ];
    final a = readAnswer(
      jsonEncode({
        'title': 't',
        'cause': 'c',
        'sureness': 'sure',
        'steps': ['a', ' '],
        'evidence': [
          {'source': 'S1', 'line': 2, 'text': 'made up'},
          {'source': 'S1', 'line': 2},
          {'source': 'S1', 'line': 3},
          {'source': 'S1', 'line': 0},
          {'source': 'S9', 'line': 1},
        ],
      }),
      sources,
    )!;
    expect([for (final e in a.evidence) e.text], ['two']);
    expect(a.steps, ['a']);
    expect(readAnswer('not json', sources), isNull);
    expect(readAnswer('[]', sources), isNull);
  });
}
