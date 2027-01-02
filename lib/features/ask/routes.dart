import 'package:go_router/go_router.dart';

import 'data/history.dart';
import 'data/subject.dart';
import 'screens/action_log_screen.dart';
import 'screens/ask_history_screen.dart';
import 'screens/ask_screen.dart';
import 'screens/ask_settings_screen.dart';
import 'screens/controls_screen.dart';
import 'screens/past_question_screen.dart';

/// What a page hands over goes through `extra`, which no link from outside can fill in.
abstract final class AskPaths {
  static const home = '/more/ask', settings = '/more/ask/settings', about = '/ask', past = '/more/ask/past';
  static const history = '/more/ask/history', controls = '/more/ask/controls', log = '/more/ask/log';
}

typedef AskRequest = ({AskSubject subject, String? question});

final askRoutes = <RouteBase>[
  GoRoute(path: AskPaths.home, builder: (_, _) => const AskScreen(AskSubject.all)),
  GoRoute(path: AskPaths.history, builder: (_, _) => const AskHistoryScreen()),
  GoRoute(path: AskPaths.controls, builder: (_, _) => const ControlsScreen()),
  GoRoute(path: AskPaths.log, builder: (_, _) => const ActionLogScreen()),
  GoRoute(path: AskPaths.settings, builder: (_, _) => const AskSettingsScreen()),
  GoRoute(
    path: AskPaths.past,
    builder: (_, s) => switch (s.extra) {
      final PastQuestion q => PastQuestionScreen(q),
      _ => const AskHistoryScreen(),
    },
  ),
  GoRoute(
    path: AskPaths.about,
    builder: (_, s) => switch (s.extra) {
      final AskRequest r => AskScreen(r.subject, question: r.question),
      _ => const AskScreen(AskSubject.all),
    },
  ),
];
