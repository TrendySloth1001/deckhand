import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../shared_resource/shared_resource.dart';

@immutable
class Deployment {
  const Deployment({
    required this.uuid,
    required this.appName,
    required this.status,
    this.appUuid,
    this.serverName,
    this.commit,
    this.commitMessage,
    this.dockerTag,
    this.pullRequest = 0,
    this.source = 'Manual',
    this.rollback = false,
    this.restartOnly = false,
    this.forced = false,
    this.createdAt,
    this.finishedAt,
  });

  factory Deployment.fromJson(Json j, {String? appUuid}) {
    final pullRequest = j.integer('pull_request_id') ?? 0;
    return Deployment(
      uuid: j.str('deployment_uuid') ?? '',
      appName: j.str('application_name') ?? 'Application',
      // The answer has only a numeric application id, but the page address has the uuid.
      appUuid: appUuid ?? RegExp('/application/([^/?#]+)').firstMatch(j.str('deployment_url') ?? '')?.group(1),
      status: j.str('status') ?? 'unknown',
      serverName: j.str('server_name'),
      commit: j.str('commit'),
      commitMessage: j.str('commit_message'),
      dockerTag: j.str('docker_registry_image_tag'),
      pullRequest: pullRequest,
      source: _source(j, pullRequest),
      rollback: j.boolean('rollback') ?? false,
      restartOnly: j.boolean('restart_only') ?? false,
      forced: j.boolean('force_rebuild') ?? false,
      createdAt: j.date('created_at'),
      finishedAt: j.date('finished_at'),
    );
  }

  final String uuid, appName, status, source;
  final String? appUuid, serverName, commit, commitMessage, dockerTag;
  final int pullRequest;
  final bool rollback, restartOnly, forced;
  final DateTime? createdAt, finishedAt;

  bool get active => status == 'queued' || status == 'in_progress';
  bool get failed => status == 'failed';

  Duration? get took {
    final from = createdAt, to = finishedAt ?? (active ? DateTime.now() : null);
    return from == null || to == null ? null : to.difference(from);
  }

  /// What was deployed, in one line.
  String get what => restartOnly
      ? 'Restart only'
      : commitMessage?.split('\n').first.trim() ?? (dockerTag == null ? source : 'Image tag $dockerTag');

  /// Same wording and order as the deployment history on the website.
  static String _source(Json j, int pullRequest) {
    bool on(String key) => j.boolean(key) ?? false;
    if (on('is_webhook')) return pullRequest > 0 ? 'Webhook · PR #$pullRequest' : 'Webhook';
    if (pullRequest > 0) return 'Pull request #$pullRequest';
    if (on('rollback')) return 'Rollback';
    if (on('is_mcp')) return 'MCP';
    if (on('is_api')) return 'API';
    return 'Manual';
  }
}

@immutable
class DeployLogEntry {
  const DeployLogEntry(this.output, {this.command, this.at, this.error = false, this.hidden = false});
  final String output;
  final String? command;
  final DateTime? at;
  final bool error, hidden;
}

/// Reads the log, which is a JSON list stored as text.
List<DeployLogEntry> parseDeployLogs(String? raw) {
  if (raw == null || raw.isEmpty) return const [];
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return [DeployLogEntry(raw)];
  }
  final rows = jsonList(decoded);
  // Sorting isn't stable, so lines without an order keep their place by index.
  final order = [for (final (i, r) in rows.indexed) (r.integer('order') ?? i, i, r)]
    ..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  return [
    for (final (_, _, r) in order)
      DeployLogEntry(
        (r.str('output') ?? '').trimRight(),
        command: r.str('command'),
        at: r.date('timestamp'),
        error: r.str('type') == 'stderr',
        hidden: r.boolean('hidden') ?? false,
      ),
  ];
}

@immutable
class DeploymentDetail {
  const DeploymentDetail(this.deployment, this.logs);
  final Deployment deployment;

  /// Null when the token may not read logs.
  final List<DeployLogEntry>? logs;
}

class DeploymentsApi {
  const DeploymentsApi(this._api);
  final ApiClient _api;

  Future<List<Deployment>> running() async => [
    for (final j in await _api.getList('/deployments')) Deployment.fromJson(j),
  ];

  Future<({int total, List<Deployment> items})> ofApp(String appUuid, {int skip = 0, int take = 5}) async {
    final j = await _api.getObject('/deployments/applications/$appUuid', query: {'skip': skip, 'take': take});
    final items = [for (final d in j.objects('deployments')) Deployment.fromJson(d, appUuid: appUuid)];
    return (total: j.integer('count') ?? items.length, items: items);
  }

  Future<DeploymentDetail> detail(String uuid) async {
    final j = await _api.getObject('/deployments/$uuid');
    return DeploymentDetail(Deployment.fromJson(j), j.containsKey('logs') ? parseDeployLogs(j.str('logs')) : null);
  }

  Future<void> cancel(String uuid) => _api.post('/deployments/$uuid/cancel');

  /// Starts deployments of resources by uuid, or of everything with a tag.
  Future<DeployResult> deploy({
    String? uuid,
    String? tag,
    bool force = false,
    int? pullRequest,
    String? dockerTag,
    String cancelPrevious = 'none',
  }) async {
    final r = await _api.post(
      '/deploy',
      body: {
        'uuid': ?uuid,
        'tag': ?tag,
        if (force) 'force': true,
        if (pullRequest != null && pullRequest > 0) 'pull_request_id': pullRequest,
        'docker_tag': ?dockerTag,
        if (cancelPrevious != 'none') 'cancel_previous': cancelPrevious,
      },
    );
    final j = r is Map ? Map<String, dynamic>.from(r) : <String, dynamic>{};
    // By tag the messages are one list and the deployments another.
    final rows = [...j.objects('deployments'), ...j.objects('details')];
    final said = j['message'];
    return DeployResult(
      messages: [
        if (said is List) ...said.map((m) => '$m') else if (said != null) '$said',
        for (final row in rows) ?row.str('message'),
      ],
      deployments: [for (final row in rows) ?row.str('deployment_uuid')],
    );
  }
}

@immutable
class DeployResult {
  const DeployResult({required this.messages, required this.deployments});
  final List<String> messages;
  final List<String> deployments;

  String get text => messages.isEmpty ? 'Deployment queued.' : messages.join('\n');
}

final deploymentsApiProvider = Provider<DeploymentsApi>((ref) => DeploymentsApi(ref.watch(apiProvider)));

/// Queued and running deployments of every application, newest first.
final runningDeploymentsProvider = FutureProvider.autoDispose<List<Deployment>>((ref) async {
  var every = const Duration(seconds: 10);
  try {
    final list = await ref.watch(deploymentsApiProvider).running();
    if (list.isNotEmpty) every = const Duration(seconds: 3);
    return list.reversed.toList();
  } finally {
    if (ref.mounted) ref.refreshEvery(every);
  }
});

final deploymentProvider = FutureProvider.autoDispose.family<DeploymentDetail, String>((ref, uuid) {
  final api = ref.watch(deploymentsApiProvider);
  return ref.refreshWhile(() => api.detail(uuid), changing: (d) => d.deployment.active);
});
