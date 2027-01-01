import 'package:go_router/go_router.dart';

import 'data/cloud.dart';
import 'data/items.dart';
import 'screens/cloud_server_screen.dart';
import 'screens/items_screen.dart';
import 'screens/keys/cloud_init_screen.dart';
import 'screens/keys/cloud_token_screen.dart';
import 'screens/keys/destination_screen.dart';
import 'screens/keys/private_key_screen.dart';
import 'screens/server_screen.dart';
import 'screens/servers_screen.dart';

final serverRoutes = <RouteBase>[
  GoRoute(path: '/servers', builder: (_, _) => const ServersScreen()),
  GoRoute(
    path: '/servers/new/:provider',
    redirect: (_, s) => CloudProvider.values.asNameMap().containsKey(s.pathParameters['provider']) ? null : '/servers',
    builder: (_, s) => CloudServerScreen(CloudProvider.values.byName(s.pathParameters['provider']!)),
  ),
  GoRoute(
    path: '/servers/:uuid',
    builder: (_, s) => ServerScreen(s.pathParameters['uuid']!, tab: s.uri.queryParameters['tab']),
  ),
  for (final (path, kind) in const [
    ('/more/private-keys', ItemKind.key),
    ('/more/cloud-tokens', ItemKind.cloudToken),
    ('/more/cloud-init', ItemKind.cloudInit),
    ('/more/destinations', ItemKind.destination),
  ]) ...[
    GoRoute(path: path, builder: (_, _) => ItemsScreen(kind)),
    GoRoute(
      path: '$path/:uuid',
      builder: (_, s) {
        final uuid = s.pathParameters['uuid']!;
        return switch (kind) {
          ItemKind.key => PrivateKeyScreen(uuid),
          ItemKind.cloudToken => CloudTokenScreen(uuid),
          ItemKind.cloudInit => CloudInitScreen(uuid),
          ItemKind.destination => DestinationScreen(uuid),
        };
      },
    ),
  ],
];
