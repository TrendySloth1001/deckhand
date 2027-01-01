import '../core/store.dart';
import 'factories.dart';
import 'seed_history.dart';
import 'seed_resources.dart';
import 'seed_settings.dart';

/// Fills a store with made-up data. Names, hosts and addresses are examples only.
void seed(Store s) {
  s.team = {
    'id': 0,
    'name': 'Example Team',
    'description': 'The root team of this pretend Coolify',
    'personal_team': true,
    'show_boarding': false,
    'is_build_server_fallback_enabled': true,
    'scan_images_on_new_servers': false,
    'created_at': stamp(DateTime.utc(2026, 1, 5, 9)),
    'updated_at': stamp(DateTime.utc(2026, 11, 2, 14, 30)),
  };
  seedSettings(s);
  _servers(s);
  final places = _projects(s);
  seedResources(s, places);
  seedHistory(s);
}

void _servers(Store s) {
  final main = newServer(
    s,
    uuid: uid('servermain'),
    name: 'apps-main',
    description: 'Runs most of the applications',
    ip: '192.0.2.10',
    privateKeyId: s.keys[0]['id'],
    settings: {
      'is_metrics_enabled': true,
      'wildcard_domain': 'https://apps.example.com',
      'public_ipv4': '192.0.2.10',
      'is_image_scan_enabled': true,
      'is_traffic_analytics_enabled': true,
    },
  );
  (main['proxy']! as Row)['last_saved_proxy_configuration'] = '''
name: coolify-proxy
networks:
  coolify:
    external: true
services:
  traefik:
    container_name: coolify-proxy
    image: 'traefik:v3.6'
    restart: unless-stopped
    ports:
      - '80:80'
      - '443:443'
    command:
      - '--ping=true'
      - '--entrypoints.http.address=:80'
      - '--entrypoints.https.address=:443'
''';
  main['_registries'] = <Row>[
    {
      'registry': 'registry.example.com',
      'logged_in': true,
      'source': 'auths',
      'username': 'deploy-bot',
      'used_by': <Row>[
        {'type': 'application', 'name': 'image-resizer', 'link': null},
      ],
    },
    {'registry': 'packages.example.com', 'logged_in': false, 'source': null, 'username': null, 'used_by': <Row>[]},
  ];
  final now = DateTime.now();
  main['_cleanups'] = [
    for (var day = 0; day < 9; day++)
      <String, Object?>{
        'uuid': uid('dockercleanup$day'),
        'status': day == 4 ? 'failed' : 'success',
        'message': day == 4
            ? 'Error: Cannot connect to the Docker daemon. Is the docker daemon running?'
            : '[{"command":"docker image prune -af","output":"Total reclaimed space: ${1.1 + day * 0.3}GB"}]',
        'finished_at': stamp(now.subtract(Duration(days: day, minutes: -1))),
        'created_at': stamp(now.subtract(Duration(days: day))),
        'updated_at': stamp(now.subtract(Duration(days: day, minutes: -1))),
      },
  ];
  final edge = newServer(
    s,
    uuid: uid('serveredge'),
    name: 'edge-two',
    description: 'Small server that is offline at the moment',
    ip: '198.51.100.24',
    port: 2222,
    user: 'deploy',
    privateKeyId: s.keys[1]['id'],
    reachable: false,
  );
  s.servers.addAll([main, edge]);
  s.destinations.addAll([
    newDestination(s, main, uuid: uid('destinationmain')),
    newDestination(s, edge, uuid: uid('destinationedge')),
  ]);
}

/// The environments by a short name.
Map<String, Row> _projects(Store s) {
  final shop = newProject(
    s,
    uuid: uid('projectshop'),
    name: 'Online shop',
    description: 'Storefront, checkout and everything around them',
  );
  final reports = newProject(
    s,
    uuid: uid('projectreports'),
    name: 'Reports',
    description: 'Numbers for the whole team',
  );
  final tools = newProject(s, uuid: uid('projecttools'), name: 'Internal tools');
  final long = newProject(
    s,
    uuid: uid('projectlong'),
    name: 'Customer communication, newsletters and everything else that sends a message to somebody',
    description:
        'This project has a long name and a long description on purpose, so that every screen that shows a project has to deal with text that does not fit on one line.',
  );
  final empty = newProject(s, uuid: uid('projectempty'), name: 'Empty project', description: 'Nothing here yet');
  final places = {
    'shop': newEnvironment(s, shop, uuid: uid('envshopproduction'), name: 'production'),
    'shop-staging': newEnvironment(s, shop, uuid: uid('envshopstaging'), name: 'staging'),
    'reports': newEnvironment(s, reports, uuid: uid('envreportsproduction'), name: 'production'),
    'tools': newEnvironment(s, tools, uuid: uid('envtoolsproduction'), name: 'production'),
    'tools-dev': newEnvironment(s, tools, uuid: uid('envtoolsdevelopment'), name: 'development'),
    'long': newEnvironment(s, long, uuid: uid('envlongproduction'), name: 'production'),
    'empty': newEnvironment(s, empty, uuid: uid('envemptyproduction'), name: 'production'),
  };
  s.sharedEnvs.addAll([
    newSharedEnv(s, type: 'team', key: 'SUPPORT_EMAIL', value: 'support@example.com', comment: 'Shown in every footer'),
    newSharedEnv(s, type: 'team', key: 'MAIL_PASSWORD', value: 'FAKE-mail-password', shownOnce: true),
    newSharedEnv(s, type: 'project', scopeId: shop['id'], key: 'CURRENCY', value: 'EUR'),
    newSharedEnv(
      s,
      type: 'project',
      scopeId: shop['id'],
      key: 'SHIPPING_RULES',
      value: '{\n  "free_from": 50,\n  "countries": ["XX", "YY"]\n}',
      multiline: true,
      literal: true,
    ),
    newSharedEnv(s, type: 'environment', scopeId: places['shop']!['id'], key: 'LOG_LEVEL', value: 'info'),
    newSharedEnv(s, type: 'server', scopeId: s.servers.first['id'], key: 'REGION', value: 'eu-example-1'),
  ]);
  return places;
}
