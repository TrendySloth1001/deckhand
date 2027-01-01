import 'package:go_router/go_router.dart';

import 'screens/backup_screen.dart';
import 'screens/database_screen.dart';
import 'screens/storage_screen.dart';
import 'screens/storages_screen.dart';

final databaseRoutes = <RouteBase>[
  GoRoute(
    path: '/databases/:uuid',
    builder: (_, s) => DatabaseScreen(s.pathParameters['uuid']!, tab: s.uri.queryParameters['tab']),
  ),
  GoRoute(
    path: '/databases/:uuid/backups/:schedule',
    builder: (_, s) =>
        BackupScreen(databaseUuid: s.pathParameters['uuid']!, scheduleUuid: s.pathParameters['schedule']!),
  ),
  GoRoute(path: '/more/storages', builder: (_, _) => const StoragesScreen()),
  GoRoute(path: '/more/storages/:uuid', builder: (_, s) => StorageScreen(s.pathParameters['uuid']!)),
];

/// Addresses that only this section links to.
abstract final class DatabaseRoutes {
  static String backup(String database, String schedule) => '/databases/$database/backups/$schedule';
  static String storage(String uuid) => '/more/storages/$uuid';
}
