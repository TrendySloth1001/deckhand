import 'package:go_router/go_router.dart';

import 'data/service.dart';
import 'screens/part_screen.dart';
import 'screens/service_screen.dart';

final serviceRoutes = <RouteBase>[
  GoRoute(
    path: '/services/:uuid',
    builder: (_, s) => ServiceScreen(uuid: s.pathParameters['uuid']!, tab: s.uri.queryParameters['tab']),
  ),
  for (final (path, database) in const [('applications', false), ('databases', true)])
    GoRoute(
      path: '/services/:uuid/$path/:sub',
      builder: (_, s) => PartScreen(
        part: PartKey(service: s.pathParameters['uuid']!, uuid: s.pathParameters['sub']!, database: database),
        tab: s.uri.queryParameters['tab'],
      ),
    ),
];
