import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/projects.dart';
import '../data/projects_repository.dart';

extension ResourceKindLook on ResourceKind {
  IconData get icon => switch (this) {
    ResourceKind.application => LucideIcons.box,
    ResourceKind.database => LucideIcons.database,
    ResourceKind.service => LucideIcons.layoutGrid,
  };

  String route(String uuid) => switch (this) {
    ResourceKind.application => Routes.application(uuid),
    ResourceKind.database => Routes.database(uuid),
    ResourceKind.service => Routes.service(uuid),
  };
}

/// One resource in a list, with a menu to start, stop or restart it.
class ResourceTile extends ConsumerWidget {
  const ResourceTile(this.resource, {super.key, required this.onChanged});
  final ResourceItem resource;

  /// Called once Coolify has accepted an action.
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = resource;
    final about = r.domain ?? r.description;
    return AppRow(
      title: r.name,
      leading: RowIcon(r.kind.icon),
      chevron: false,
      onTap: () => context.push(r.kind.route(r.uuid)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 2,
            children: [
              StatusBadge(r.status, small: true),
              Text(r.type, maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
          if (about != null) Text(about, maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      ),
      trailing: AppIconButton(
        LucideIcons.ellipsisVertical,
        label: 'Actions for ${r.name}',
        onPressed: () => _menu(context, ref),
      ),
    );
  }

  void _menu(BuildContext context, WidgetRef ref) {
    final r = resource;
    final isApp = r.kind == ResourceKind.application;
    final up = r.status.running || r.status.changing;
    void run(ResourceAction action, String done, {String? ask, String? button}) =>
        _run(context, ref, action, done, ask: ask, button: button);
    showActions(
      context,
      title: r.name,
      actions: [
        SheetAction('Open', LucideIcons.arrowRight, () => context.push(r.kind.route(r.uuid))),
        if (isApp)
          SheetAction(
            up ? 'Redeploy' : 'Deploy',
            LucideIcons.rocket,
            () => run(ResourceAction.start, 'Deployment queued'),
            help: 'Builds the newest version and starts it.',
          )
        else if (!up)
          SheetAction('Start', LucideIcons.play, () => run(ResourceAction.start, 'Starting')),
        if (up) ...[
          SheetAction(
            'Restart',
            LucideIcons.rotateCw,
            () => run(
              ResourceAction.restart,
              'Restarting',
              ask: '${r.name} will be unavailable for a moment.',
              button: 'Restart',
            ),
          ),
          SheetAction(
            'Stop',
            LucideIcons.square,
            () => run(
              ResourceAction.stop,
              'Stopping',
              ask: '${r.name} will be unavailable until you start it again.',
              button: 'Stop',
            ),
            danger: true,
          ),
        ],
      ],
    );
  }

  Future<void> _run(
    BuildContext context,
    WidgetRef ref,
    ResourceAction action,
    String done, {
    String? ask,
    String? button,
  }) async {
    final repository = ref.read(projectsRepositoryProvider);
    if (ask != null) {
      final sure = await confirmAction(
        context,
        title: '$button ${resource.name}?',
        text: ask,
        button: button!,
        danger: action == ResourceAction.stop,
      );
      if (sure == null || !context.mounted) return;
    }
    String? skipped;
    final ok = await runAction(context, () async => skipped = await repository.run(resource, action));
    if (!ok || !context.mounted) return;
    toast(context, skipped ?? done, tone: skipped == null ? Tone.success : Tone.neutral);
    onChanged();
  }
}
