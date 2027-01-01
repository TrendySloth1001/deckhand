import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../../core/format/format.dart';
import '../../../ui/status.dart';

const deploymentsPerPage = 10;

class AppDeployment {
  AppDeployment(Json j)
    : uuid = j.str('deployment_uuid') ?? '',
      rawStatus = j.str('status'),
      commit = j.str('commit'),
      message = j.str('commit_message'),
      pullRequest = j.integer('pull_request_id') ?? 0,
      restart = j.boolean('restart_only') ?? false,
      rollback = j.boolean('rollback') ?? false,
      trigger = j.boolean('is_webhook') == true
          ? 'Webhook'
          : j.boolean('is_api') == true
          ? 'API'
          : 'Manual',
      createdAt = j.date('created_at'),
      finishedAt = j.date('finished_at');

  // The logs that come with each deployment are not kept: they are large and shown elsewhere.
  final String uuid, trigger;
  final String? rawStatus, commit, message;
  final int pullRequest;
  final bool restart, rollback;
  final DateTime? createdAt, finishedAt;

  ResourceStatus get status => ResourceStatus.deployment(rawStatus);
  bool get running => status.changing;

  /// Coolify takes the commit of any production deployment that worked.
  bool get canRollBackTo => rawStatus == 'finished' && pullRequest == 0 && commit != null && commit != 'HEAD';

  String get title => restart
      ? 'Restart'
      : rollback
      ? 'Roll back to ${shortCommit(commit)}'
      : message?.split('\n').first ?? 'Deployment';

  String get details => [
    if (pullRequest > 0) 'Preview #$pullRequest',
    if (commit != null) shortCommit(commit),
    trigger,
    timeAgo(createdAt),
    if (createdAt != null && finishedAt != null) duration(finishedAt!.difference(createdAt!)),
  ].join(' · ');
}

typedef DeploymentPage = ({int total, List<AppDeployment> rows});

/// One page of an application's history, newest first. Page 0 is the newest.
final appDeploymentsProvider = FutureProvider.autoDispose.family<DeploymentPage, ({String uuid, int page, int size})>((
  ref,
  at,
) async {
  ref.refreshEvery(const Duration(seconds: 15));
  final j = await ref
      .watch(apiProvider)
      .getObject('/deployments/applications/${at.uuid}', query: {'skip': at.page * at.size, 'take': at.size});
  final rows = [for (final d in j.objects('deployments')) AppDeployment(d)];
  if (ref.mounted && rows.any((d) => d.running)) ref.refreshEvery(const Duration(seconds: 4));
  return (total: j.integer('count') ?? rows.length, rows: rows);
});

class RollbackImage {
  RollbackImage(Json j)
    : tag = j.str('tag') ?? '',
      createdAt = j.date('created_at'),
      current = j.boolean('is_current') ?? false,
      fromRegistry = j.str('source') == 'registry';
  final String tag;
  final DateTime? createdAt;
  final bool current, fromRegistry;
}

final rollbackImagesProvider = FutureProvider.autoDispose.family<List<RollbackImage>, String>((ref, uuid) async {
  final j = await ref.watch(apiProvider).getObject('/applications/$uuid/rollback-images');
  return [for (final i in j.objects('images')) RollbackImage(i)];
});
