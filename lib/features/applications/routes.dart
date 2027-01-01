import 'package:go_router/go_router.dart';

import '../../ui/ui.dart';

final applicationRoutes = <RouteBase>[
  GoRoute(path: '/applications/:uuid', builder: (_, _) => const AppPage(title: 'Application', children: [SkeletonList()])),
];
