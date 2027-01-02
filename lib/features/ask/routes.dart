import 'package:go_router/go_router.dart';

import 'data/history.dart';
import 'data/subject.dart';
import 'screens/ask_home_screen.dart';
import 'screens/ask_screen.dart';
import 'screens/ask_settings_screen.dart';
import 'screens/past_question_screen.dart';

/// What a page hands over goes through `extra`, which no link from outside can fill in.
abstract final class AskPaths {
  static const home = '/more/ask', settings = '/more/ask/settings', about = '/ask', past = '/more/ask/past';
}

typedef AskRequest = ({AskSubject subject, String? question});

final askRoutes = <RouteBase>[
  GoRoute(path: AskPaths.home, builder: (_, _) => const AskHomeScreen()),
  GoRoute(path: AskPaths.settings, builder: (_, _) => const AskSettingsScreen()),
  GoRoute(
    path: AskPaths.past,
    builder: (_, s) => switch (s.extra) {
      final PastQuestion q => PastQuestionScreen(q),
      _ => const AskHomeScreen(),
    },
  ),
  GoRoute(
    path: AskPaths.about,
    builder: (_, s) => switch (s.extra) {
      final AskRequest r => AskScreen(r.subject, question: r.question),
      _ => const AskHomeScreen(),
    },
  ),
];
