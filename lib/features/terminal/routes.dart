import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';

import 'screens/setup_screen.dart';
import 'screens/shell_screen.dart';
import 'screens/targets_screen.dart';
import 'screens/terminal_screen.dart';

final terminalRoutes = <RouteBase>[
  GoRoute(path: '/terminal', builder: (_, _) => const TerminalScreen()),
  GoRoute(
    path: '/terminal/:server/targets',
    builder: (_, s) => TargetsScreen(
      s.pathParameters['server']!,
      of: s.uri.queryParameters['of'],
      name: s.uri.queryParameters['name'],
    ),
  ),
  GoRoute(path: '/terminal/:server/setup', builder: (_, s) => SetupScreen(s.pathParameters['server']!)),
  GoRoute(
    path: '/terminal/:server',
    builder: (_, s) => ShellScreen(
      key: ValueKey(s.uri.toString()),
      serverUuid: s.pathParameters['server']!,
      container: s.uri.queryParameters['container'],
      sessionId: s.uri.queryParameters['session'],
      another: s.uri.queryParameters.containsKey('new'),
    ),
  ),
];
