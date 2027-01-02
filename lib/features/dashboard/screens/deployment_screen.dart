import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../../ask/data/subject.dart';
import '../../ask/widgets/ask_card.dart';
import '../data/deployments.dart';
import '../widgets/deploy_actions.dart';
import '../widgets/deployment_log.dart';

class DeploymentScreen extends ConsumerStatefulWidget {
  const DeploymentScreen(this.uuid, {super.key});
  final String uuid;
  @override
  ConsumerState<DeploymentScreen> createState() => _DeploymentScreenState();
}

class _DeploymentScreenState extends ConsumerState<DeploymentScreen> {
  String _tab = 'logs';

  @override
  Widget build(BuildContext context) {
    final provider = deploymentProvider(widget.uuid);
    final value = ref.watch(provider);
    final detail = value.value;
    final d = detail?.deployment;
    final sideBySide = MediaQuery.sizeOf(context).width >= Breaks.twoColumns;
    Widget details(DeploymentDetail x) => RefreshIndicator(
      color: context.c.accentText,
      backgroundColor: context.c.raised,
      onRefresh: () async {
        ref.invalidate(provider);
        try {
          await ref.read(provider.future);
        } catch (_) {
          // Shown above the details.
        }
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(12),
        children: [_Details(x.deployment)],
      ),
    );
    return AppPage(
      title: d?.appName ?? 'Deployment',
      subtitle: d == null
          ? null
          : Text('${ResourceStatus.deployment(d.status).label} · ${duration(d.took)} · ${d.source}'),
      tabs: sideBySide || detail == null
          ? null
          : AppTabs(
              tabs: const [AppTab('logs', 'Logs'), AppTab('details', 'Details')],
              selected: _tab,
              onSelect: (t) => setState(() => _tab = t),
            ),
      bottomBar: d == null ? null : _actions(d),
      body: detail == null
          ? SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: AsyncView(
                value: value,
                onRetry: () => ref.invalidate(provider),
                data: (_) => const SizedBox.shrink(),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (value.hasError)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: AppButton(
                      'Not up to date. Try again',
                      icon: LucideIcons.refreshCw,
                      expand: true,
                      onPressed: () => ref.invalidate(provider),
                    ),
                  ),
                if (d != null && d.failed && d.appUuid != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                    child: AskCard(AskSubject(SubjectKind.deployment, d.uuid, d.appName, appUuid: d.appUuid, failed: true), short: true),
                  ),
                Expanded(
                  child: sideBySide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(width: 360, child: details(detail)),
                            Expanded(child: DeploymentLog(detail)),
                          ],
                        )
                      : IndexedStack(
                          index: _tab == 'logs' ? 0 : 1,
                          sizing: StackFit.expand,
                          children: [DeploymentLog(detail), details(detail)],
                        ),
                ),
              ],
            ),
    );
  }

  Widget? _actions(Deployment d) {
    if (d.active) {
      return AppButton(
        'Cancel deployment',
        icon: LucideIcons.circleX,
        kind: ButtonKind.danger,
        expand: true,
        onPressed: () => cancelDeployment(context, ref, d),
      );
    }
    if (d.appUuid == null) return null;
    return AppButton(
      'Redeploy',
      icon: LucideIcons.rocket,
      kind: ButtonKind.primary,
      expand: true,
      onPressed: () => redeploy(context, ref, d),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details(this.d);
  final Deployment d;

  @override
  Widget build(BuildContext context) {
    final status = ResourceStatus.deployment(d.status);
    final commit = d.commit == null || d.commit == 'HEAD' ? null : d.commit;
    final how = [
      if (d.rollback) 'Rollback to an earlier version',
      if (d.restartOnly) 'Restart without building',
      if (d.forced) 'Rebuild without cache',
    ];
    return AppSection(
      title: 'Details',
      padded: false,
      child: AppRows(
        children: [
          DetailRow('Status', status.label, child: StatusBadge(status)),
          if (d.appUuid != null)
            AppRow(
              title: d.appName,
              leading: const RowIcon(LucideIcons.box),
              subtitle: const Text('Application'),
              onTap: () => context.push(Routes.application(d.appUuid!)),
            )
          else
            DetailRow('Application', d.appName),
          DetailRow('Triggered by', d.source),
          DetailRow('Commit', commit, copyable: true, emptyText: 'Latest'),
          if (d.commitMessage != null) DetailRow('Commit message', d.commitMessage),
          if (d.dockerTag != null) DetailRow('Image tag', d.dockerTag, copyable: true),
          if (how.isNotEmpty) DetailRow('Type', how.join(', ')),
          DetailRow('Server', d.serverName, emptyText: 'Unknown'),
          DetailRow('Started', dateTime(d.createdAt)),
          DetailRow(
            'Finished',
            d.finishedAt == null ? null : dateTime(d.finishedAt),
            emptyText: d.active ? 'Still running' : 'Unknown',
          ),
          DetailRow('Duration', duration(d.took)),
        ],
      ),
    );
  }
}
