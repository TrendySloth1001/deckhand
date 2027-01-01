import '../core/api.dart';
import '../core/deployments.dart';
import '../core/serialize.dart';
import '../core/store.dart';
import '../core/validate.dart';
import 'lookup.dart';

void registerDeployments(Api api) {
  Row json(Ctx c, Row row) => clean(row, hide: c.sensitive ? const [] : const ['logs']);
  Row find(Ctx c) =>
      c.store.deployments.where((row) => row['deployment_uuid'] == c.p('uuid')).firstOrNull ??
      c.fail(404, 'Deployment not found.');

  api.get(
    '/deployments',
    (c) => [
      for (final row in c.store.deployments)
        if (const {'queued', 'in_progress'}.contains(row['status'])) json(c, row),
    ],
  );
  api.get('/deployments/{uuid}', (c) => json(c, find(c)));
  api.get('/deployments/applications/{uuid}', (c) {
    validate(c.request.url.queryParameters, {
      'skip': 'nullable|integer|min:0',
      'take': 'nullable|integer|min:1',
    }, plainMessages: true);
    final all = deploymentsOf(c.store, findApplication(c));
    return {
      'count': all.length,
      'deployments': [
        for (final row in all.skip(int.parse(c.q('skip') ?? '0')).take(int.parse(c.q('take') ?? '10'))) json(c, row),
      ],
    };
  });
  api.post('/deployments/{uuid}/cancel', (c) {
    final row = find(c);
    if (!const {'queued', 'in_progress'}.contains(row['status'])) {
      c.fail(400, 'Deployment cannot be cancelled. Current status: ${row['status']}');
    }
    cancelDeployment(c.store, row);
    c.audit('api.deployment.cancelled', type: 'application', resource: row['_application']! as Row);
    return {
      'message': 'Deployment cancelled successfully.',
      'deployment_uuid': row['deployment_uuid'],
      'status': row['status'],
    };
  });
  api.post('/deploy', _deploy);
}

Object? _deploy(Ctx c) {
  final uuids = c.input('uuid');
  final tags = c.input('tag');
  final pr = int.tryParse('${c.input('pull_request_id') ?? c.input('pr') ?? 0}') ?? 0;
  final dockerTag = c.filled('docker_tag') ? '${c.input('docker_tag')}' : null;
  final cancel = '${c.input('cancel_previous') ?? 'none'}'.toLowerCase();
  if (!const {'none', 'queued', 'building'}.contains(cancel)) {
    c.fail(400, 'cancel_previous must be one of: none, queued, building.');
  }
  if (uuids != null && tags != null) {
    c.fail(400, 'You can only use uuid or tag, not both.');
  }
  if (tags != null && pr > 0) {
    c.fail(400, 'You can only use tag or pr, not both.');
  }
  if (dockerTag != null && pr == 0) {
    c.fail(400, 'docker_tag requires pull_request_id.');
  }
  final force = c.boolean('force');
  if (tags != null) return _byTags(c, '$tags', force, cancel);
  if (uuids == null) c.fail(400, 'You must provide uuid or tag.');

  final result = <Row>[];
  for (final uuid in '$uuids'.split(',').where((u) => u.isNotEmpty).toSet()) {
    final resource = c.store.find(c.store.resources.toList(), uuid);
    if (resource == null) continue;
    Row? preview;
    if (pr > 0) {
      preview = (resource['_previews'] as List<Row>? ?? const [])
          .where((row) => row['pull_request_id'] == pr)
          .firstOrNull;
      if (preview == null) {
        result.add({'message': 'Pull request $pr not found for this resource.', 'resource_uuid': uuid});
        continue;
      }
    }
    final (:message, :deployment) = _deployOne(
      c,
      resource,
      force: force,
      pullRequest: pr,
      gitType: preview?['git_type'] as String?,
      dockerTag: dockerTag,
      cancel: cancel,
    );
    result.add({'message': message, 'resource_uuid': uuid, 'deployment_uuid': ?deployment});
  }
  if (result.isEmpty) c.fail(404, 'No resources found.');
  return {'deployments': result};
}

/// By tag the answer has another shape: `message` is a list, `details` the deployments.
Object? _byTags(Ctx c, String tags, bool force, String cancel) {
  final messages = <String>[];
  final details = <Row>[];
  for (final name in tags.split(',').where((t) => t.isNotEmpty).toSet()) {
    final tag = c.store.tags.where((row) => row['name'] == name).firstOrNull;
    if (tag == null) continue;
    final tagged = [
      for (final row in c.store.applications.followedBy(c.store.services))
        if ((row['_tags']! as List<Row>).contains(tag)) row,
    ];
    if (tagged.isEmpty) messages.add('No resources found for tag $name.');
    for (final resource in tagged) {
      final (:message, :deployment) = _deployOne(c, resource, force: force, cancel: cancel);
      messages.add(message);
      if (deployment != null) {
        details.add({'resource_uuid': resource['uuid'], 'deployment_uuid': deployment});
      }
    }
  }
  if (messages.isEmpty) c.fail(404, 'No resources found with this tag.');
  return {'message': messages, if (details.isNotEmpty) 'details': details};
}

({String message, String? deployment}) _deployOne(
  Ctx c,
  Row resource, {
  bool force = false,
  int pullRequest = 0,
  String? gitType,
  String? dockerTag,
  String cancel = 'none',
}) {
  final name = resource['name'];
  switch (typeOf(resource)) {
    case 'application':
      if (dockerTag != null && resource['build_pack'] != 'dockerimage') {
        return (message: 'docker_tag can only be used with Docker Image applications.', deployment: null);
      }
      final result = queueDeployment(
        c.store,
        resource,
        force: force,
        pullRequestId: pullRequest,
        gitType: gitType,
        dockerTag: dockerTag,
        cancelPrevious: cancel,
      );
      if (result.status == 'skipped') {
        return (message: result.message, deployment: result.uuid);
      }
      c.audit('api.deployment.triggered', type: 'application', resource: resource);
      return (message: 'Application $name deployment queued.', deployment: result.uuid);
    case 'service':
      startLater(c.store, partsOf(resource));
      c.audit('api.service.deployed', type: 'service', resource: resource);
      return (message: 'Service $name started. It could take a while, be patient.', deployment: null);
    default:
      startLater(c.store, [resource]);
      c.audit('api.database.started', type: 'database', resource: resource);
      return (message: 'Database $name started.', deployment: null);
  }
}
