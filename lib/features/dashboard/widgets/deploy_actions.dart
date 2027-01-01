import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/deployment_history.dart';
import '../data/deployments.dart';
import '../data/overview.dart';

Future<void> cancelDeployment(BuildContext context, WidgetRef ref, Deployment d) async {
  final yes = await confirmAction(
    context,
    title: 'Cancel this deployment?',
    text: '${d.appName} keeps running the version it has now.',
    button: 'Cancel deployment',
    danger: true,
  );
  if (yes == null || !context.mounted) return;
  // The row that asked can be gone by the time the answer comes, and its ref with it.
  final app = ProviderScope.containerOf(context, listen: false);
  final api = ref.read(deploymentsApiProvider);
  await runAction(context, () => api.cancel(d.uuid), done: 'Deployment cancelled');
  // Also after an error: it has usually just ended by itself.
  app.invalidate(deploymentProvider(d.uuid));
  app.invalidate(runningDeploymentsProvider);
  if (d.appUuid != null && app.exists(deploymentHistoryProvider)) {
    app.read(deploymentHistoryProvider.notifier).refreshApp(d.appUuid!);
  }
}

Future<void> redeploy(BuildContext context, WidgetRef ref, Deployment d) async {
  final chosen = await confirmAction(
    context,
    title: 'Redeploy ${d.appName}?',
    text: d.pullRequest > 0
        ? 'This deploys pull request #${d.pullRequest} again with the current settings.'
        : 'This starts a new deployment with the current settings. It may use a newer commit than this one.',
    button: 'Redeploy',
    options: const [ConfirmOption('force', 'Rebuild without cache', help: 'Slower, but starts from scratch.')],
  );
  if (chosen == null || !context.mounted) return;
  await _deploy(
    context,
    ref,
    () => ref
        .read(deploymentsApiProvider)
        .deploy(uuid: d.appUuid, pullRequest: d.pullRequest, force: chosen.contains('force')),
    replace: true,
  );
}

Future<void> _deploy(
  BuildContext context,
  WidgetRef ref,
  Future<DeployResult> Function() send, {
  bool replace = false,
}) async {
  DeployResult? result;
  await runAction(context, () async => result = await send());
  if (result == null || !context.mounted) return;
  ref.invalidate(runningDeploymentsProvider);
  _showResult(context, result!, replace: replace);
}

/// Opens the new deployment when there is exactly one; Coolify also answers 200 when it started none.
void _showResult(BuildContext context, DeployResult result, {bool replace = false}) {
  final started = result.deployments;
  toast(context, result.text, tone: started.isEmpty ? Tone.neutral : Tone.success);
  if (started.length != 1) return;
  final route = Routes.deployment(started.single);
  replace ? context.pushReplacement(route) : context.push(route);
}

/// Deploys a resource, or the applications and services with a tag, with every choice Coolify's deploy call has.
Future<void> startDeploy(BuildContext context, WidgetRef ref) async {
  List<ResourceSummary> resources = const [];
  List<({String uuid, String name})> tags = const [];
  final ok = await runAction(context, () async {
    resources = await ref.read(allResourcesProvider.future);
    tags = await ref.read(allTagsProvider.future);
  });
  if (!ok || !context.mounted) return;
  if (resources.isEmpty) return toast(context, 'There is nothing to deploy yet.');
  final apps = {
    for (final r in resources)
      if (r.kind == ResourceKind.application) r.uuid,
  };
  bool byTag(Map<String, Object?> v) => v['what'] == 'tag';
  bool isApp(Map<String, Object?> v) => !byTag(v) && apps.contains(v['uuid']);
  DeployResult? result;
  await showFormSheet(
    context,
    title: 'Deploy',
    saveLabel: 'Deploy',
    changesOnly: false,
    initial: const {'what': 'uuid', 'cancel_previous': 'none'},
    fields: [
      if (tags.isNotEmpty)
        const FieldSpec(
          'what',
          'Deploy by',
          kind: FieldKind.select,
          options: [
            Option('uuid', 'Resource'),
            Option('tag', 'Tag', help: 'All applications and services with this tag.'),
          ],
        ),
      FieldSpec(
        'uuid',
        'Resource',
        kind: FieldKind.select,
        required: true,
        visibleWhen: (v) => !byTag(v),
        options: [for (final r in resources) Option(r.uuid, r.name, help: r.typeLabel)],
      ),
      FieldSpec(
        'tag',
        'Tag',
        kind: FieldKind.select,
        required: true,
        visibleWhen: byTag,
        options: [for (final t in tags) Option(t.name, t.name)],
      ),
      const FieldSpec('force', 'Rebuild without cache', kind: FieldKind.toggle),
      const FieldSpec(
        'cancel_previous',
        'Deployments already waiting',
        kind: FieldKind.select,
        options: [
          Option('none', 'Keep them'),
          Option('queued', 'Cancel queued ones'),
          Option('building', 'Cancel queued and running ones'),
        ],
      ),
      FieldSpec(
        'pull_request_id',
        'Pull request number',
        kind: FieldKind.number,
        help: 'Only to deploy a preview.',
        visibleWhen: isApp,
        validate: (v) => v is num && (v < 1 || v != v.roundToDouble()) ? 'Enter a whole number above 0.' : null,
      ),
      FieldSpec(
        'docker_tag',
        'Image tag of the preview',
        help: 'Only for Docker image applications.',
        visibleWhen: (v) => isApp(v) && '${v['pull_request_id'] ?? ''}'.trim().isNotEmpty,
      ),
    ],
    onSave: (v) async {
      result = await ref
          .read(deploymentsApiProvider)
          .deploy(
            uuid: byTag(v) ? null : v['uuid'] as String?,
            tag: byTag(v) ? v['tag'] as String? : null,
            force: v['force'] == true,
            cancelPrevious: v['cancel_previous'] as String? ?? 'none',
            pullRequest: (v['pull_request_id'] as num?)?.toInt(),
            dockerTag: v['docker_tag'] as String?,
          );
    },
  );
  if (result == null || !context.mounted) return;
  ref.invalidate(runningDeploymentsProvider);
  _showResult(context, result!);
}
