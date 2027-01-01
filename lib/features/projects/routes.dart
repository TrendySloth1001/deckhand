import 'package:go_router/go_router.dart';

import '../../ui/ui.dart';

final projectRoutes = <RouteBase>[
  GoRoute(path: '/projects', builder: (_, _) => const AppPage(title: 'Projects', children: [SkeletonList()])),
  GoRoute(path: '/projects/:uuid', builder: (_, _) => const AppPage(title: 'Project', children: [SkeletonList()])),
  GoRoute(path: '/projects/:uuid/env/:env', builder: (_, _) => const AppPage(title: 'Environment', children: [SkeletonList()])),
  GoRoute(path: '/projects/:uuid/env/:env/new', builder: (_, _) => const AppPage(title: 'New resource', children: [SkeletonList()])),
];
