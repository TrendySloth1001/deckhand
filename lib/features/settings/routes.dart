import 'package:go_router/go_router.dart';

import '../../core/router.dart';
import 'data/notifications.dart';
import 'screens/about_screen.dart';
import 'screens/appearance_screen.dart';
import 'screens/channel_screen.dart';
import 'screens/connections_screen.dart';
import 'screens/email_screen.dart';
import 'screens/instance_screen.dart';
import 'screens/more_screen.dart';
import 'screens/notifications_screen.dart';
import 'screens/team_screen.dart';

final settingsRoutes = <RouteBase>[
  GoRoute(path: Routes.more, builder: (_, _) => const MoreScreen()),
  GoRoute(path: '/more/appearance', builder: (_, _) => const AppearanceScreen()),
  GoRoute(path: '/more/connections', builder: (_, _) => const ConnectionsScreen()),
  GoRoute(path: '/more/notifications', builder: (_, _) => const NotificationsScreen()),
  for (final channel in NotificationChannel.values)
    GoRoute(path: channel.route, builder: (_, _) => ChannelScreen(channel)),
  GoRoute(path: '/more/team', builder: (_, _) => const TeamScreen()),
  GoRoute(path: '/more/email', builder: (_, _) => const EmailScreen()),
  GoRoute(path: '/more/instance', builder: (_, _) => const InstanceScreen()),
  GoRoute(path: '/more/about', builder: (_, _) => const AboutScreen()),
];
