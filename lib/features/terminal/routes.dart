import 'package:go_router/go_router.dart';

import '../../ui/ui.dart';

final terminalRoutes = <RouteBase>[
  GoRoute(path: '/terminal', builder: (_, _) => const AppPage(title: 'Terminal', children: [SkeletonList()])),
  GoRoute(path: '/terminal/:server', builder: (_, _) => const AppPage(title: 'Terminal', children: [SkeletonList()])),
];
