import 'package:deckhand/core/api/json.dart';
import 'package:deckhand/core/router.dart';
import 'package:flutter/material.dart';

import 'support.dart';

void main() {
  appTest('the list shows each server and opens it', Routes.servers, (tester, app) async {
    expect(find.text('Ready'), findsOneWidget);
    expect(find.text('Not reachable'), findsOneWidget);
    await tester.hit('apps-main');
    expect(find.text('Coolify can reach this server and deploy to it.'), findsOneWidget);
    expect(find.text('Set up SSH'), findsOneWidget);
  });

  appTest('validating asks Coolify, and the page follows', Routes.server(edgeServer), (tester, app) async {
    expect(find.textContaining('Connection timed out'), findsOneWidget);
    await tester.hit('Validate');
    expect(find.text('Checking the server'), findsOneWidget);
    final events = await tester.askList(app, '/audit-events');
    expect(events.any((e) => '$e'.contains('api.server.validated')), isTrue);
  });

  appTest('resources open their own page', Routes.server(mainServer, tab: 'resources'), (tester, app) async {
    expect(find.text('storefront'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'nothing like this');
    await tester.pump();
    expect(find.text('No matching resources'), findsOneWidget);
  });

  appTest('settings are rows first, and an edit sends the change', Routes.server(mainServer, tab: 'settings'), (
    tester,
    app,
  ) async {
    expect(find.byType(TextField), findsNothing);
    await tester.edit('Builds');
    await tester.fill('Concurrent builds *', '0');
    await tester.hit('Save');
    expect(find.text('Enter a number of 1 or more.'), findsOneWidget);
    await tester.fill('Concurrent builds *', '4');
    await tester.hit('Save');
    final s = await tester.ask(app, '/servers/$mainServer');
    expect(s.object('settings')!['concurrent_builds'], 4);
    expect(find.byType(TextField), findsNothing);
  });

  appTest('a problem that Coolify finds is shown in the form', Routes.server(mainServer, tab: 'settings'), (
    tester,
    app,
  ) async {
    await tester.edit('General');
    await tester.fill('Name *', 'ab');
    await tester.hit('Save');
    expect(find.textContaining('at least 3'), findsOneWidget);
    expect(find.text('Edit general'), findsOneWidget);
  });

  appTest('the proxy restarts, switches and saves its configuration', Routes.server(mainServer, tab: 'proxy'), (
    tester,
    app,
  ) async {
    await tester.hit('Restart');
    await tester.hit('Restart');
    expect(find.textContaining('traefik:v3.6'), findsNothing);
    await tester.edit('Configuration');
    await tester.enterText(find.byType(TextField), 'name: café-proxy\n');
    await tester.hit('Save');
    var p = await tester.ask(app, '/servers/$mainServer/proxy');
    expect(p['configuration'], 'name: café-proxy\n');
    await tester.hit('Switch proxy');
    await tester.hit('Caddy');
    await tester.hit('Switch');
    p = await tester.ask(app, '/servers/$mainServer/proxy');
    expect(p['proxy_type'], 'CADDY');
    final events = await tester.askList(app, '/audit-events');
    expect(events.any((e) => '$e'.contains('api.proxy.restarted')), isTrue);
  });

  appTest('cleanup runs, and its output can be read', Routes.server(mainServer, tab: 'cleanup'), (tester, app) async {
    await tester.hit('Run now');
    await tester.hit('Clean up');
    final runs = await tester.askList(app, '/servers/$mainServer/docker-cleanup/executions');
    expect(runs.length, 10);
    await tester.hit('Failed');
    expect(find.textContaining('Cannot connect to the Docker daemon'), findsOneWidget);
  });

  appTest('Sentinel saves a number', Routes.server(mainServer, tab: 'sentinel'), (tester, app) async {
    await tester.edit('Metrics');
    await tester.fill('History (days) *', '30');
    await tester.hit('Save');
    final s = await tester.ask(app, '/servers/$mainServer/sentinel');
    expect(s['sentinel_metrics_history_days'], 30);
  });

  appTest('a log drain needs its details', Routes.server(mainServer, tab: 'drains'), (tester, app) async {
    await tester.edit('Axiom');
    await tester.hit('Send logs');
    await tester.hit('Save');
    expect(find.textContaining('dataset name is required'), findsWidgets);
    await tester.fill('API key', 'FAKE-key');
    await tester.fill('Dataset name', 'logs');
    await tester.hit('Save');
    final s = await tester.ask(app, '/servers/$mainServer/log-drains');
    expect(s['is_logdrain_axiom_enabled'], true);
  });

  appTest('image scanning and the host key', Routes.server(mainServer, tab: 'security'), (tester, app) async {
    await tester.edit('Image scanning');
    await tester.hit('1 CPU');
    await tester.hit('2 CPUs');
    await tester.hit('Save');
    final s = await tester.ask(app, '/servers/$mainServer/image-scanning');
    expect(s['image_scan_cpus'], 2);
    await tester.hit(find.byTooltip('Host key actions'));
    await tester.hit('Reset');
    await tester.hit('Reset');
    final server = await tester.ask(app, '/servers/$mainServer');
    expect(server.object('settings')!['ssh_host_key'], isNull);
  });

  appTest('the tunnel turns on', Routes.server(mainServer, tab: 'tunnel'), (tester, app) async {
    await tester.hit('Turn on');
    await tester.hit('Turn on');
    expect((await tester.ask(app, '/servers/$mainServer/cloudflare-tunnel'))['is_cloudflare_tunnel'], true);
  });

  appTest('registry logins are checked, added and removed', Routes.server(mainServer, tab: 'registries'), (
    tester,
    app,
  ) async {
    await tester.hit('registry.example.com');
    await tester.hit('Check login');
    expect(find.text('The login for registry.example.com works.'), findsOneWidget);
    await tester.hit('Log in');
    await tester.fill('Registry *', 'example.org:5000');
    await tester.fill('Username *', 'me');
    await tester.fill('Password or token *', 'FAKE');
    await tester.hit(find.text('Log in'));
    var list = (await tester.ask(app, '/servers/$mainServer/registries')).objects('registries');
    expect(list.map((r) => r['registry']), contains('example.org:5000'));
    await tester.hit('example.org:5000');
    await tester.hit('Log out');
    await tester.hit('Log out');
    list = (await tester.ask(app, '/servers/$mainServer/registries')).objects('registries');
    expect(list.map((r) => r['registry']), isNot(contains('example.org:5000')));
  });

  appTest('a transfer starts and shows how it goes', Routes.server(mainServer, tab: 'manage'), (tester, app) async {
    await tester.hit('Transfer server');
    await tester.fill('Address of the other Coolify *', 'https://other.example.com');
    await tester.fill('API token of the other Coolify *', 'FAKE-token');
    await tester.hit('Transfer');
    final t = await tester.ask(app, '/servers/$mainServer/transfer');
    expect(t.object('migration')!['target_url'], 'https://other.example.com');
  });

  appTest('deleting needs the name', Routes.server(edgeServer, tab: 'manage'), (tester, app) async {
    await tester.hit('Delete server');
    await tester.hit('Delete');
    expect(await tester.askList(app, '/servers'), hasLength(2));
    await tester.fill('edge-two', 'edge-two');
    await tester.hit('Delete all resources');
    await tester.hit('Delete');
    expect(await tester.askList(app, '/servers'), hasLength(1));
    expect(find.text('Servers'), findsWidgets);
  });

  appTest('a server with resources is kept unless they go too', Routes.server(mainServer, tab: 'manage'), (
    tester,
    app,
  ) async {
    await tester.hit('Delete server');
    await tester.fill('apps-main', 'apps-main');
    await tester.hit('Delete');
    expect(find.textContaining('Server has resources'), findsOneWidget);
    expect(await tester.askList(app, '/servers'), hasLength(2));
  });

  appTest(
    'without read:sensitive, secrets are explained',
    Routes.server(mainServer, tab: 'registries'),
    (tester, app) async {
      expect(find.text("Your token can't read the logins"), findsOneWidget);
      await tester.go(app, Routes.server(mainServer, tab: 'proxy'));
      expect(find.text("Hidden: your token can't read secrets"), findsOneWidget);
      await tester.go(app, Routes.server(mainServer, tab: 'sentinel'));
      expect(find.text("Hidden: your token can't read secrets"), findsNWidgets(3));
    },
    token: MockCoolify.deployToken,
  );

  appTest('a server that is gone says so', Routes.server('nothere'), (tester, app) async {
    expect(find.text('Not found'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  appTest('a token that can only read gets a plain refusal', Routes.server(mainServer), (tester, app) async {
    await tester.hit('Validate');
    expect(find.textContaining('Missing required permissions'), findsOneWidget);
  }, token: MockCoolify.readToken);
}
