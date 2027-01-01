import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import 'screens/application_screen.dart';
import 'screens/preview_screen.dart';
import 'screens/settings/settings_screen.dart';

final applicationRoutes = <RouteBase>[
  GoRoute(
    path: '/applications/:uuid',
    builder: (_, s) => ApplicationScreen(
      s.pathParameters['uuid']!,
      key: ValueKey(s.pathParameters['uuid']),
      tab: s.uri.queryParameters['tab'],
    ),
  ),
  GoRoute(
    path: '/applications/:uuid/settings/:section',
    builder: (_, s) => ApplicationSettingsScreen(s.pathParameters['uuid']!, s.pathParameters['section']!),
  ),
  GoRoute(
    path: '/applications/:uuid/previews/:pr',
    builder: (_, s) => PreviewScreen(s.pathParameters['uuid']!, int.tryParse(s.pathParameters['pr']!) ?? 0),
  ),
];

/// Pages that only this section links to.
String applicationSettingsRoute(String uuid, String section) => '/applications/$uuid/settings/$section';
String applicationPreviewRoute(String uuid, int pr) => '/applications/$uuid/previews/$pr';
