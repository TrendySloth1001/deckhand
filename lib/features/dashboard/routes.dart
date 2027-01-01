import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import '../../core/router.dart';
import '../shared_resource/shared_resource.dart';
import 'screens/activity_screen.dart';
import 'screens/audit_screen.dart';
import 'screens/deployment_screen.dart';
import 'screens/home_screen.dart';
import 'screens/resource_vulnerabilities_screen.dart';
import 'screens/search_screen.dart';
import 'screens/vulnerabilities_screen.dart';

final dashboardRoutes = <RouteBase>[
  GoRoute(path: Routes.home, builder: (_, _) => const HomeScreen()),
  GoRoute(path: Routes.activity, builder: (_, _) => const ActivityScreen()),
  GoRoute(
    path: '/deployments/:uuid',
    builder: (_, s) => DeploymentScreen(s.pathParameters['uuid']!, key: ValueKey(s.pathParameters['uuid'])),
  ),
  GoRoute(path: Routes.search, builder: (_, _) => const SearchScreen()),
  GoRoute(path: Routes.audit, builder: (_, _) => const AuditScreen()),
  GoRoute(path: Routes.vulnerabilities, builder: (_, _) => const VulnerabilitiesScreen()),
  // One resource; the kind is application, database or service.
  GoRoute(
    path: '${Routes.vulnerabilities}/:kind/:uuid',
    builder: (_, s) => ResourceVulnerabilitiesScreen(
      kind: ResourceKind.values.asNameMap()[s.pathParameters['kind']] ?? ResourceKind.application,
      uuid: s.pathParameters['uuid']!,
    ),
  ),
];
