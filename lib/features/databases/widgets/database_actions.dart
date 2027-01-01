import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../ui/ui.dart';
import '../data/database.dart';

/// The line under the title: the status, then the project and environment. When there is little room
/// the project is cut first, because production or staging is what you need to see before you stop something.
class DatabaseStatusLine extends StatelessWidget {
  const DatabaseStatusLine(this.db, {super.key});
  final Database db;

  @override
  Widget build(BuildContext context) {
    final project = db.project?.str('name'), environment = db.environment?.str('name');
    Widget text(String s) => Text(s, maxLines: 1, overflow: TextOverflow.ellipsis);
    return LayoutBuilder(
      builder: (_, box) => Row(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth * (environment == null ? 1 : 0.6)),
            child: StatusBadge(db.status, small: true),
          ),
          if (environment != null)
            Expanded(
              child: LayoutBuilder(
                builder: (_, rest) => Row(
                  children: [
                    Flexible(child: text('  ·  ${project ?? 'Project'}')),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: rest.maxWidth),
                      child: text(' / $environment'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Start, or restart and stop.
class DatabaseActionBar extends ConsumerWidget {
  const DatabaseActionBar(this.db, {super.key});
  final Database db;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repository = ref.watch(databaseRepositoryProvider);

    Future<void> run(Future<void> Function(String) action, String done) async {
      await runAction(context, () => action(db.uuid), done: done);
      // Also after a failure: it usually means the status shown here was old.
      if (context.mounted) ref.invalidate(databaseProvider(db.uuid));
    }

    Future<void> restart() async {
      final ok = await confirmAction(
        context,
        title: 'Restart ${db.name}?',
        text: 'Apps lose their connection for a moment. New settings are used from then on.',
        button: 'Restart',
      );
      if (ok != null) await run(repository.restart, 'Restarting');
    }

    Future<void> stop() async {
      final ok = await confirmAction(
        context,
        title: 'Stop ${db.name}?',
        text: 'Apps that use this database stop working until you start it again. The data stays.',
        button: 'Stop',
        danger: true,
      );
      if (ok != null) await run(repository.stop, 'Stopping');
    }

    return ActionBar(
      buttons: db.stopped
          ? [
              AppButton(
                'Start',
                kind: ButtonKind.primary,
                expand: true,
                onPressed: () => run(repository.start, 'Starting'),
              ),
            ]
          : [
              AppButton('Restart', expand: true, onPressed: restart),
              AppButton('Stop', kind: ButtonKind.danger, expand: true, onPressed: stop),
            ],
    );
  }
}
