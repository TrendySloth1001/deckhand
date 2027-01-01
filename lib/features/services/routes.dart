import 'package:go_router/go_router.dart';

import '../../ui/ui.dart';

final serviceRoutes = <RouteBase>[
  GoRoute(path: '/services/:uuid', builder: (_, _) => const AppPage(title: 'Service', children: [SkeletonList()])),
];
