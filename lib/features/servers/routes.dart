import 'package:go_router/go_router.dart';

import '../../ui/ui.dart';

final serverRoutes = <RouteBase>[
  GoRoute(path: '/servers', builder: (_, _) => const AppPage(title: 'Servers', children: [SkeletonList()])),
  GoRoute(path: '/servers/:uuid', builder: (_, _) => const AppPage(title: 'Server', children: [SkeletonList()])),
];
