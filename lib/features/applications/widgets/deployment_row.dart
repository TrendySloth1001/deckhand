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
    return AppRow(
      title: d.title,
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Text(d.details), const SizedBox(height: 2), StatusBadge(d.status, small: true)],
      ),
      onTap: () => context.push(Routes.deployment(d.uuid)),
      chevron: false,
      trailing: d.running
          ? AppIconButton(LucideIcons.circleX, label: 'Cancel deployment', onPressed: () => _cancel(context, ref))
          : d.canRollBackTo
          ? AppIconButton(
              LucideIcons.undo2,
              label: 'Roll back to this',
              onPressed: () => AppActions(context, ref, app).rollBack(d.commit!, shortCommit(d.commit)),
            )
          : Icon(Icons.chevron_right, size: 17, color: context.c.fgFaint),
    );
  }
}
