import 'package:go_router/go_router.dart';

import '../../ui/ui.dart';

final databaseRoutes = <RouteBase>[
  GoRoute(path: '/databases/:uuid', builder: (_, _) => const AppPage(title: 'Database', children: [SkeletonList()])),
];
