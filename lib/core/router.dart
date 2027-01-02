import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/applications/routes.dart';
import '../features/connect/sign_in_screen.dart';
import '../features/dashboard/routes.dart';
import '../features/databases/routes.dart';
import '../features/projects/routes.dart';
import '../features/servers/routes.dart';
import '../features/services/routes.dart';
import '../features/ask/routes.dart';
import '../features/settings/routes.dart';
import '../features/shared_resource/routes.dart';
import '../features/shell/app_shell.dart';
import '../features/terminal/routes.dart';
import '../ui/ui.dart';
import 'auth/session.dart';

/// Every address inside the app, so sections can link to each other without importing each other.
/// Open details with `context.push(Routes.server(uuid))`, and main tabs with `context.go`.
abstract final class Routes {
  static const signIn = '/sign-in', home = '/', projects = '/projects', servers = '/servers', activity = '/activity', more = '/more';

  /// Adding a second Coolify while signed in.
  static const addConnection = '/more/add-connection';
  static const search = '/search', audit = '/audit', terminal = '/terminal', vulnerabilities = '/vulnerabilities';

  /// Every app of every project on one page.
  static const apps = '/apps', databases = '/apps?show=databases';

  /// From a GitHub repository to a deployment.
  static const import = '/import';

  static String project(String uuid) => '/projects/$uuid';
  static String environment(String projectUuid, String envNameOrUuid) => '/projects/$projectUuid/env/${Uri.encodeComponent(envNameOrUuid)}';
  static String newResource(String projectUuid, String envNameOrUuid) => '${environment(projectUuid, envNameOrUuid)}/new';
  static String application(String uuid, {String? tab}) => _tab('/applications/$uuid', tab);
  static String database(String uuid, {String? tab}) => _tab('/databases/$uuid', tab);
  static String service(String uuid, {String? tab}) => _tab('/services/$uuid', tab);
  static String server(String uuid, {String? tab}) => _tab('/servers/$uuid', tab);
  /// Scan results. [kind] is application, database or service.
  static String vulnerabilitiesOf(String kind, String uuid) => '/vulnerabilities/$kind/$uuid';
  static String serviceDns(String uuid) => '/more/dns/services/$uuid';
  static String deployment(String uuid) => '/deployments/$uuid';

  /// The containers of one resource, to open a shell in.
  static String console(String serverUuid, {required String of, required String name}) =>
      Uri(path: '/terminal/$serverUuid/targets', queryParameters: {'of': of, 'name': name}).toString();

  /// A shell on a server, or inside a container when [container] is given.
  static String shell(String serverUuid, {String? container}) =>
      Uri(path: '/terminal/$serverUuid', queryParameters: container == null ? null : {'container': container}).toString();

  /// Sections of the More tab: appearance, connections, private-keys, cloud-tokens, integration-tokens, cloud-init,
  /// notifications, storages, sources, shared-variables, destinations, tags, team, email, secret-managers, dns, about.
  static String settings(String section) => '/more/$section';

  static String _tab(String path, String? tab) => tab == null ? path : '$path?tab=$tab';
}

final routerProvider = Provider<GoRouter>((ref) {
  final changed = ValueNotifier(0);
  ref.onDispose(changed.dispose);
  // Only signing in or out moves the person; a renamed connection doesn't.
  ref.listen(sessionProvider.select((s) => (s.isLoading && !s.hasValue, s.value?.active?.id)), (_, _) => changed.value++);
  final router = GoRouter(
    refreshListenable: changed,
    redirect: (_, state) {
      final s = ref.read(sessionProvider);
      if (s.isLoading && !s.hasValue) return null;
      final signedIn = s.value?.active != null;
      final atSignIn = state.matchedLocation == Routes.signIn;
      if (!signedIn) return atSignIn ? null : Routes.signIn;
      return atSignIn ? Routes.home : null;
    },
    errorBuilder: (context, _) => AppPage(
      title: 'Not found',
      children: [EmptyState(icon: LucideIcons.searchX, title: 'This page is not here', action: AppButton('Go home', onPressed: () => context.go(Routes.home)))],
    ),
    routes: [
      GoRoute(path: Routes.signIn, builder: (_, _) => const SignInScreen()),
      ShellRoute(
        // The page on top, which is not where the shell's own state points after a push.
        builder: (context, _, child) => AppShell(location: GoRouter.of(context).state.matchedLocation, child: child),
        routes: [
          ...dashboardRoutes,
          ...projectRoutes,
          ...applicationRoutes,
          ...databaseRoutes,
          ...serviceRoutes,
          ...serverRoutes,
          ...terminalRoutes,
          GoRoute(path: Routes.addConnection, builder: (_, _) => const SignInScreen(adding: true)),
          ...sharedResourceRoutes,
          ...settingsRoutes,
          ...askRoutes,
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
