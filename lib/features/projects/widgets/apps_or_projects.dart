import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../ui/ui.dart';

/// Switches between all apps on one page and the same apps by project.
class AppsOrProjects extends StatelessWidget {
  const AppsOrProjects({super.key, required this.apps});
  final bool apps;

  @override
  Widget build(BuildContext context) => AppSegmented<bool>(
    options: const [Option(true, 'All apps'), Option(false, 'Projects')],
    value: apps,
    onChanged: (v) {
      if (v != apps) context.go(v ? Routes.apps : Routes.projects);
    },
  );
}
