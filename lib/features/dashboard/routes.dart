import 'package:go_router/go_router.dart';

import '../../ui/ui.dart';

final dashboardRoutes = <RouteBase>[
  GoRoute(path: '/', builder: (_, _) => const AppPage(title: 'Home', children: [SkeletonList()])),
  GoRoute(path: '/activity', builder: (_, _) => const AppPage(title: 'Activity', children: [SkeletonList()])),
  GoRoute(path: '/deployments/:uuid', builder: (_, _) => const AppPage(title: 'Deployment', children: [SkeletonList()])),
  GoRoute(path: '/search', builder: (_, _) => const AppPage(title: 'Search', children: [SkeletonList()])),
  GoRoute(path: '/audit', builder: (_, _) => const AppPage(title: 'Audit log', children: [SkeletonList()])),
  GoRoute(path: '/vulnerabilities', builder: (_, _) => const AppPage(title: 'Vulnerabilities', children: [SkeletonList()])),
];
