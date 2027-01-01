import 'package:deckhand/core/api/json.dart';
import 'package:deckhand/core/api/providers.dart';
import 'package:deckhand/core/router.dart';
import 'package:deckhand/features/servers/data/items.dart';
import 'package:deckhand/features/servers/data/server.dart';
import 'package:deckhand/features/servers/data/servers_repository.dart';
import 'package:deckhand/features/servers/screens/tabs/settings_tab.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
    await tester.fill('Keep measurements for *', '30');
    await tester.hit('Save');
    final s = await tester.ask(app, '/servers/$mainServer/sentinel');
    expect(s['sentinel_metrics_history_days'], 30);
    expect(find.text('30 days'), findsOneWidget);
    expect(find.textContaining('(days)'), findsNothing);
  });

  appTest('schedules are words, with a list of usual times', Routes.server(mainServer, tab: 'cleanup'), (
    tester,
    app,
  ) async {
    expect(find.text('Every day at 00:00'), findsOneWidget);
    await tester.edit('Schedule');
    await tester.hit(find.text('Every day at 00:00').last);
    await tester.hit('Every Sunday at 00:00');
    await tester.hit('Save');
    expect((await tester.ask(app, '/servers/$mainServer/docker-cleanup'))['docker_cleanup_frequency'], 'weekly');
    await tester.go(app, Routes.server(mainServer, tab: 'settings'));
    await tester.edit('Disk usage');
    await tester.fill('Notify above *', '70');
    await tester.hit('Save');
    var s = (await tester.ask(app, '/servers/$mainServer')).object('settings')!;
    final before = s['server_disk_usage_check_frequency'];
    expect(s['server_disk_usage_notification_threshold'], 70);
    await tester.edit('Disk usage');
    await tester.hit(find.byWidgetPredicate((w) => w is AppSelect && w.label == 'Check frequency *'));
    await tester.hit('Another time');
    await tester.fill('Cron expression *', '30 3 * * 1');
    await tester.hit('Save');
    s = (await tester.ask(app, '/servers/$mainServer')).object('settings')!;
    expect(s['server_disk_usage_check_frequency'], allOf('30 3 * * 1', isNot(before)));
    expect(find.text('Every Monday at 03:30'), findsOneWidget);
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

  appTest('a second log drain is refused, and the first one named', Routes.server(mainServer, tab: 'drains'), (
    tester,
    app,
  ) async {
    await tester.runAsync(
      () => app
          .read(apiProvider)
          .patch(
            '/servers/$mainServer/log-drains',
            body: {
              'is_logdrain_axiom_enabled': true,
              'logdrain_axiom_api_key': 'FAKE',
              'logdrain_axiom_dataset_name': 'logs',
            },
          ),
    );
    for (final drain in ['New Relic', 'Custom Fluent Bit']) {
      await tester.edit(drain);
      await tester.hit(find.widgetWithText(AppSwitchRow, 'Send logs'));
      await tester.hit('Save');
      expect(find.textContaining('Axiom already gets the logs'), findsOneWidget, reason: drain);
      await tester.hit('Cancel');
      await tester.hit('Discard');
    }
    final s = await tester.ask(app, '/servers/$mainServer/log-drains');
    expect((s['is_logdrain_newrelic_enabled'], s['is_logdrain_custom_enabled']), (false, false));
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

  appTest(
    'a transfer without a known result is finished by hand, and then only the archive is deleted',
    Routes.server(mainServer, tab: 'manage'),
    (tester, app) async {
      await tester.hit('Transfer server');
      await tester.fill('Address of the other Coolify *', 'https://lost.example.com');
      await tester.fill('API token of the other Coolify *', 'FAKE-token');
      await tester.hit('Transfer');
      await settle(tester);
      app.invalidate(serverPartProvider((mainServer, ServerPart.transfer)));
      await settle(tester);
      expect(find.text('Result not known'), findsOneWidget);
      await tester.hit('Mark as transferred');
      await tester.fill('apps-main', 'apps-main');
      await tester.hit('Mark as transferred');
      expect(find.text('Transferred away'), findsOneWidget);
      final t = await tester.ask(app, '/servers/$mainServer/transfer');
      expect(t.object('transfer')!['target_instance_url'], 'https://lost.example.com');
      await tester.hit('Delete server');
      expect(find.textContaining('Nothing on the server changes'), findsOneWidget);
      expect(find.textContaining('no longer undo the transfer'), findsOneWidget);
      expect(find.byType(AppSwitchRow), findsNothing);
      await tester.fill('apps-main', 'apps-main');
      await tester.hit('Delete');
      expect(await tester.askList(app, '/servers'), hasLength(1));
    },
  );

  appTest('erasing the data of resources is said plainly, and is off', Routes.server(mainServer, tab: 'manage'), (
    tester,
    app,
  ) async {
    await tester.hit('Delete server');
    final erase = find.widgetWithText(AppSwitchRow, 'Also remove their containers, volumes and files from the server');
    expect(tester.widget<AppSwitchRow>(erase).value, false);
    expect(tester.widget<AppSwitchRow>(erase).help, contains('deleted for good'));
  });

  for (final (name, ip, shown) in [
    ('of Coolify itself', 'host.docker.internal', false),
    ('elsewhere', '192.0.2.9', true),
  ]) {
    testWidgets('the public addresses of a server $name are ${shown ? '' : 'not '}settings here', (tester) async {
      tester.view.physicalSize = const Size(800, 6000);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [itemsProvider.overrideWith((ref, _) async => [])],
          child: MaterialApp(
            theme: buildTheme(AppColors.from(accent: accents.first.color, brightness: Brightness.light)),
            home: Scaffold(body: SingleChildScrollView(child: SettingsTab(Server.fromJson({'uuid': 'x', 'ip': ip})))),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Public IPv4'), shown ? findsOneWidget : findsNothing);
      expect(find.text('On the website'), shown ? findsNothing : findsOneWidget);
    });
  }

  appTest('logging out of a registry needs the phone lock', Routes.server(mainServer, tab: 'registries'), (
    tester,
    app,
  ) async {
    final lock = watchLock(app)..allow = false;
    await tester.hit('registry.example.com');
    await tester.hit('Log out');
    await tester.hit('Log out');
    expect(lock.asked, 1);
    final list = (await tester.ask(app, '/servers/$mainServer/registries')).objects('registries');
    expect(list.firstWhere((r) => r['registry'] == 'registry.example.com')['logged_in'], true);
  });

  appTest('a cleanup that deletes volumes needs the phone lock', Routes.server(mainServer, tab: 'cleanup'), (
    tester,
    app,
  ) async {
    final lock = watchLock(app)..allow = false;
    await tester.hit('Run now');
    await tester.hit('Clean up');
    expect(lock.asked, 0);
    await tester.hit('Run now');
    await tester.hit('Also delete unused volumes');
    await tester.hit('Clean up');
    expect(lock.asked, 1);
    expect(await tester.askList(app, '/servers/$mainServer/docker-cleanup/executions'), hasLength(10));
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
