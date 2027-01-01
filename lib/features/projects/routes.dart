import 'package:go_router/go_router.dart';

import '../../core/router.dart';
import '../../ui/ui.dart';
import 'data/git_sources.dart';
import 'screens/apps_screen.dart';
import 'screens/environment_screen.dart';
import 'screens/import_screen.dart';
import 'screens/new_resource_screen.dart';
import 'screens/project_screen.dart';
import 'screens/projects_screen.dart';
import 'screens/source_screen.dart';
import 'screens/sources_screen.dart';

final projectRoutes = <RouteBase>[
  GoRoute(
    path: Routes.apps,
    builder: (_, s) => AppsScreen(key: s.pageKey, show: s.uri.queryParameters['show']),
  ),
  GoRoute(path: Routes.import, builder: (_, _) => const ImportScreen()),
  GoRoute(path: '/projects', builder: (_, _) => const ProjectsScreen()),
  GoRoute(path: '/projects/:uuid', builder: (_, s) => ProjectScreen(s.pathParameters['uuid']!)),
  GoRoute(
    path: '/projects/:uuid/env/:env',
    builder: (_, s) => EnvironmentScreen(project: s.pathParameters['uuid']!, environment: s.pathParameters['env']!),
  ),
  GoRoute(
    path: '/projects/:uuid/env/:env/new',
    builder: (_, s) => NewResourceScreen(project: s.pathParameters['uuid']!, environment: s.pathParameters['env']!),
  ),
  GoRoute(path: '/more/sources', builder: (_, _) => const SourcesScreen()),
  GoRoute(
    path: '/more/sources/:provider/:id',
    builder: (_, s) {
      final provider = GitProvider.values.asNameMap()[s.pathParameters['provider']];
      final id = int.tryParse(s.pathParameters['id']!);
      return provider == null || id == null
          ? const AppPage(
              title: 'Git source',
              children: [EmptyState(icon: LucideIcons.searchX, title: 'This source is not here')],
            )
          : SourceScreen(provider: provider, id: id);
    },
  ),
];
