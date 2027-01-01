import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/application.dart';
import '../data/deployments.dart';
import '../data/repository.dart';
import 'app_actions.dart';

/// A deployment in this application's history. Opens its log.
class DeploymentRow extends ConsumerWidget {
  const DeploymentRow(this.app, this.deployment, {super.key});
  final AppInfo app;
  final AppDeployment deployment;

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(applicationRepositoryProvider);
    final ok = await confirmAction(
      context,
      title: 'Cancel this deployment?',
      text: 'The version that is running now stays online.',
      button: 'Cancel deployment',
      danger: true,
    );
    if (ok == null || !context.mounted) return;
    final done = await runAction(context, () => repo.cancelDeployment(deployment.uuid), done: 'Deployment cancelled');
    if (done && context.mounted) ref.invalidate(appDeploymentsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = deployment;
    final status = StatusBadge(d.status, small: true);
    final action = d.running
        ? AppIconButton(LucideIcons.circleX, label: 'Cancel deployment', onPressed: () => _cancel(context, ref))
        : d.canRollBackTo
        ? AppIconButton(
            LucideIcons.undo2,
            label: 'Roll back to this',
            onPressed: () => AppActions(context, ref, app).rollBack(d.commit!, shortCommit(d.commit)),
          )
        : null;
    // As in the Activity list: the status is at the end, and under the text when the letters are large.
    final below = MediaQuery.textScalerOf(context).scale(10) > 13 && !Breaks.isWide(context);
    return AppRow(
      title: d.title,
      subtitle: below
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(d.details), status])
          : Text(d.details),
      onTap: () => context.push(Routes.deployment(d.uuid)),
      chevron: action == null,
      trailing: below
          ? action
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: status),
                ?action,
              ],
            ),
    );
  }
}
