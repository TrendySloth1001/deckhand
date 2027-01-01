import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/deployments.dart';
import 'deploy_actions.dart';
import 'status_row.dart';

class DeploymentRow extends ConsumerWidget {
  const DeploymentRow(this.deployment, {super.key, this.cancellable = false});
  final Deployment deployment;
  final bool cancellable;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = deployment;
    final facts = [
      d.source,
      if (d.took != null) duration(d.took),
      if (!d.active) timeAgo(d.createdAt) else ?d.serverName,
    ];
    return StatusRow(
      title: d.appName,
      leading: LogoById(d.appUuid, d.appName),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (d.what != d.source) Text(d.what, maxLines: 1, overflow: TextOverflow.ellipsis),
          Text(facts.join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
      ),
      status: StatusBadge(ResourceStatus.deployment(d.status), small: true),
      action: cancellable
          ? AppIconButton(
              LucideIcons.circleX,
              label: 'Cancel deployment of ${d.appName}',
              onPressed: () => cancelDeployment(context, ref, d),
            )
          : null,
      onTap: () => context.push(Routes.deployment(d.uuid)),
    );
  }
}
