import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import 'resource_ref.dart';
import 'screens/dns_screen.dart';
import 'screens/integration_tokens_screen.dart';
import 'screens/secret_managers_screen.dart';
import 'screens/service_dns_screen.dart';
import 'screens/shared_variables_screen.dart';
import 'screens/storage_screen.dart';
import 'screens/tags_screen.dart';
import 'screens/task_screen.dart';

// These pages show no resource name, so the address alone is enough.
ResourceRef _resource(ResourceKind kind, GoRouterState s) =>
    ResourceRef(kind: kind, uuid: s.pathParameters['uuid']!, name: '');

final sharedResourceRoutes = <RouteBase>[
  for (final kind in ResourceKind.values) ...[
    GoRoute(
      path: '/${kind.path}/:uuid/storages/:storage',
      builder: (_, s) => StorageScreen(_resource(kind, s), s.pathParameters['storage']!, key: ValueKey(s.uri.path)),
    ),
    if (kind != ResourceKind.database)
      GoRoute(
        path: '/${kind.path}/:uuid/tasks/:task',
        builder: (_, s) => TaskScreen(_resource(kind, s), s.pathParameters['task']!, key: ValueKey(s.uri.path)),
      ),
    GoRoute(
      path: '/more/secret-managers/${kind.path}/:uuid',
      builder: (_, s) => ResourceSecretManagerScreen(_resource(kind, s)),
    ),
  ],
  GoRoute(
    path: '/more/shared-variables',
    builder: (_, s) => SharedVariablesScreen(tab: s.uri.queryParameters['tab']),
  ),
  GoRoute(path: '/more/tags', builder: (_, _) => const TagsScreen()),
  GoRoute(path: '/more/integration-tokens', builder: (_, _) => const IntegrationTokensScreen()),
  GoRoute(path: '/more/integration-tokens/:uuid', builder: (_, s) => IntegrationTokenScreen(s.pathParameters['uuid']!)),
  GoRoute(path: '/more/secret-managers', builder: (_, _) => const SecretManagersScreen()),
  GoRoute(path: '/more/dns', builder: (_, _) => const DnsScreen()),
  GoRoute(path: '/more/dns/services/:uuid', builder: (_, s) => ServiceDnsScreen(s.pathParameters['uuid']!)),
];
