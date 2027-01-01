import 'package:go_router/go_router.dart';

import '../../ui/ui.dart';

final settingsRoutes = <RouteBase>[
  GoRoute(path: '/more', builder: (_, _) => const AppPage(title: 'More', children: [SkeletonList()])),
  GoRoute(path: '/more/:section', builder: (_, _) => const AppPage(title: 'Settings', children: [SkeletonList()])),
];
