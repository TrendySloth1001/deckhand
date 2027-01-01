import 'dart:convert';

import 'serialize.dart';
import 'store.dart';

class _Line {
  const _Line(this.at, this.output, {this.command, this.type = 'stdout', this.hidden = false});

  /// Milliseconds after the deployment started.
  final int at;
  final String output;
  final String? command;
  final String type;
  final bool hidden;
}

const _queueDelay = Duration(milliseconds: 1500);

/// Queues a deployment the way Coolify's `queue_application_deployment()` does. The
/// result has status `queued` or `skipped`, a message and the deployment uuid.
({String status, String message, String uuid}) queueDeployment(
  Store store,
  Row app, {
  bool force = false,
  bool restartOnly = false,
  bool rollback = false,
  int pullRequestId = 0,
  String? commit,
  String? gitType,
  String? dockerTag,
  String cancelPrevious = 'none',
}) {
  final sha = commit ?? '${app['git_commit_sha']}';
  if (cancelPrevious != 'none') {
    for (final other in deploymentsOf(store, app)) {
      final status = other['status'];
      if (other['pull_request_id'] == pullRequestId &&
          (status == 'queued' || status == 'in_progress' && cancelPrevious == 'building')) {
        cancelDeployment(store, other);
      }
    }
  }
  final same = deploymentsOf(store, app).where(
    (d) =>
        const {'queued', 'in_progress'}.contains(d['status']) &&
        d['commit'] == sha &&
        d['pull_request_id'] == pullRequestId,
  );
  if (same.isNotEmpty && !force && !restartOnly && !rollback) {
    return (
      status: 'skipped',
      message: 'Deployment already queued for this commit.',
      uuid: '${same.first['deployment_uuid']}',
    );
  }
  final row = newDeployment(
    store,
    app,
    at: DateTime.now(),
    commit: sha,
    force: force,
    restartOnly: restartOnly,
    rollback: rollback,
    pullRequestId: pullRequestId,
    gitType: gitType,
    dockerTag: dockerTag,
    isApi: true,
  );
  store.after(_queueDelay, () {
    row['_ready'] = true;
    _startWaiting(store);
  });
  return (status: 'queued', message: 'Deployment queued.', uuid: '${row['deployment_uuid']}');
}

Row newDeployment(
  Store store,
  Row app, {
  required DateTime at,
  String? uuid,
  String? commit,
  String commitMessage = 'Show the delivery date on the order page',
  bool force = false,
  bool restartOnly = false,
  bool rollback = false,
  int pullRequestId = 0,
  String? gitType,
  String? dockerTag,
  bool isApi = false,
  bool isWebhook = false,
}) {
  final id = uuid ?? store.newUuid();
  final server = store.serverOf(app);
  final path =
      '/project/${store.projectOf(app)['uuid']}'
      '/environment/${store.environmentOf(app)['uuid']}'
      '/application/${app['uuid']}/deployment/$id';
  final row = <String, Object?>{
    'id': store.nextId(),
    'application_id': '${app['id']}',
    'deployment_uuid': id,
    'pull_request_id': pullRequestId,
    'docker_registry_image_tag': dockerTag,
    'configuration_hash': null,
    'configuration_snapshot': null,
    'configuration_diff': null,
    'force_rebuild': force,
    'commit': commit ?? app['git_commit_sha'],
    'commit_message': app['build_pack'] == 'dockerimage' ? null : commitMessage,
    'status': 'queued',
    'is_webhook': isWebhook,
    'is_api': isApi,
    'is_mcp': false,
    'logs': null,
    'current_process_id': null,
    'restart_only': restartOnly,
    'rollback': rollback,
    'git_type': gitType,
    'server_id': server['id'],
    'application_name': app['name'],
    'server_name': server['name'],
    'deployment_url': path,
    'destination_id': '${app['destination_id']}',
    'only_this_server': false,
    'parent_deployment_uuid': null,
    'finished_at': null,
    'created_at': stamp(at),
    'updated_at': stamp(at),
    '_application': app,
  };
  store.deployments.add(row);
  return row;
}

/// The newest first.
List<Row> deploymentsOf(Store store, Row app) => [
  for (final row in store.deployments.reversed)
    if (row['_application'] == app) row,
];

/// Starts the queued deployments that may run: one per application, and as many per
/// server as `concurrent_builds` allows.
void _startWaiting(Store store) {
  for (final row in [...store.deployments]) {
    if (row['status'] != 'queued' || row['_ready'] != true) continue;
    final running = store.deployments.where((d) => d['status'] == 'in_progress');
    final server = store.byId(store.servers, row['server_id'])!;
    final limit = (server['settings']! as Row)['concurrent_builds']! as int;
    if (running.any((d) => d['_application'] == row['_application']) ||
        running.where((d) => d['server_id'] == row['server_id']).length >= limit) {
      continue;
    }
    _run(store, row);
  }
}

void _run(Store store, Row row) {
  final app = row['_application']! as Row;
  row['status'] = 'in_progress';
  row['current_process_id'] = '${store.random.nextInt(90000) + 1000}';
  store.touch(row);
  final failure = failureOf(store, app);
  final script = _script(store, app, row, failure);
  for (final line in script) {
    store.after(Duration(milliseconds: line.at), () {
      if (row['status'] == 'in_progress') _append(row, line, DateTime.now());
    });
  }
  store.after(Duration(milliseconds: script.last.at + 400), () {
    if (row['status'] != 'in_progress') return;
    row['status'] = failure == null ? 'finished' : 'failed';
    row['finished_at'] = store.now;
    row['current_process_id'] = null;
    store.touch(row);
    if (failure == null) {
      final pullRequest = row['pull_request_id'];
      final target = pullRequest == 0
          ? app
          : (app['_previews']! as List<Row>).where((p) => p['pull_request_id'] == pullRequest).firstOrNull;
      target?['status'] = app['health_check_enabled'] == true ? 'running:healthy' : 'running:unknown';
      target?['last_online_at'] = rawStamp(DateTime.now());
    }
    _startWaiting(store);
  });
}

void cancelDeployment(Store store, Row row) {
  row['status'] = 'cancelled-by-user';
  row['finished_at'] = store.now;
  row['current_process_id'] = null;
  _append(row, const _Line(0, 'Deployment cancelled by user via API.', type: 'stderr'), DateTime.now());
  store.touch(row);
  store.after(Duration.zero, () => _startWaiting(store));
}

/// Gives a made-up past deployment its end and its complete log.
void finishInPast(Store store, Row row, String status) {
  final app = row['_application']! as Row;
  final start = DateTime.parse('${row['created_at']}').add(const Duration(seconds: 2));
  final failure = status == 'failed' ? failureOf(store, app) ?? 'health' : null;
  var script = _script(store, app, row, failure);
  if (status == 'cancelled-by-user') {
    script = [...script.take(5), _Line(script[4].at + 900, 'Deployment cancelled by user.', type: 'stderr')];
  }
  for (final line in script) {
    _append(row, line, start.add(Duration(milliseconds: line.at * 6)));
  }
  row['status'] = status;
  row['finished_at'] = stamp(start.add(Duration(milliseconds: script.last.at * 6 + 400)));
  row['updated_at'] = row['finished_at'];
}

/// Coolify stores the log as a JSON string of entries.
void _append(Row row, _Line line, DateTime at) {
  final logs = row['logs'] as String?;
  final entries = logs == null ? <Object?>[] : jsonDecode(logs) as List<Object?>;
  entries.add({
    'command': line.command,
    'output': line.output,
    'type': line.type,
    'timestamp': stamp(at),
    'hidden': line.hidden,
    'batch': 1,
    'order': entries.length + 1,
  });
  row['logs'] = jsonEncode(entries);
}

/// Why this application cannot be deployed, or null.
String? failureOf(Store store, Row app) => !store.isFunctional(store.serverOf(app))
    ? 'server'
    : app['_failsToBuild'] == true
    ? 'build'
    : null;

List<_Line> _script(Store store, Row app, Row row, String? failure) {
  final server = store.serverOf(app);
  final uuid = '${app['uuid']}';
  final deployment = '${row['deployment_uuid']}';
  final commit = '${row['commit']}';
  final short = commit.length > 7 ? commit.substring(0, 7) : commit;
  final pack = '${app['build_pack']}';
  final image = pack == 'dockerimage'
      ? '${app['docker_registry_image_name']}:'
            '${row['docker_registry_image_tag'] ?? app['docker_registry_image_tag']}'
      : '$uuid:$commit';
  if (failure == 'server') {
    return [
      _Line(200, 'Starting deployment of ${app['name']} to ${server['name']}.'),
      _Line(
        2500,
        'ssh: connect to host ${server['ip']} port ${server['port']}: Connection timed out',
        command: 'docker version',
        type: 'stderr',
        hidden: true,
      ),
      _Line(
        2700,
        'Error: The server is not reachable. Validate the server connection and deploy again.',
        type: 'stderr',
      ),
      const _Line(2900, 'Deployment failed. Removing the new version of your application.', type: 'stderr'),
    ];
  }
  if (row['restart_only'] == true) {
    return [
      _Line(200, 'Restarting ${app['name']} on ${server['name']}.'),
      _Line(900, '[{"Id":"sha256:5e0f0c1d"}]', command: "docker images -q '$image' 2>/dev/null", hidden: true),
      _Line(1400, 'Image found ($image) with the same Git Commit SHA. Restarting container.'),
      const _Line(2200, 'Removing old containers.'),
      _Line(3000, '$uuid-101530221000', command: 'docker rm -f $uuid-101530221000', hidden: true),
      const _Line(3900, 'New container started.'),
      const _Line(4600, 'Rolling update completed.'),
    ];
  }
  final lines = <_Line>[
    _Line(200, 'Starting deployment of ${app['name']} to ${server['name']}.'),
    _Line(600, 'Preparing container with helper image: ghcr.io/coollabsio/coolify-helper:1.0.12.'),
    _Line(
      1000,
      'f3b1c0a9d8e7',
      command:
          'docker run -d --network coolify --name $deployment --rm '
          '-v /var/run/docker.sock:/var/run/docker.sock ghcr.io/coollabsio/coolify-helper:1.0.12',
      hidden: true,
    ),
  ];
  if (pack == 'dockerimage') {
    lines.addAll([
      _Line(2400, 'Pulling image $image.'),
      _Line(
        4200,
        'Digest: sha256:9b1f4c6e2d3a8f7b5c0e1d2f3a4b5c6d7e8f9a0b1c2d3e4f5a6b7c8d9e0f1a2b\n'
        'Status: Downloaded newer image for $image',
        command: 'docker pull $image',
        hidden: true,
      ),
    ]);
  } else {
    final repository = app['git_repository'];
    lines.addAll([
      _Line(1600, '----------------------------------------'),
      _Line(1800, 'Importing $repository:${app['git_branch']} (commit sha $commit) to /artifacts/$deployment.'),
      _Line(
        2400,
        "Cloning into '/artifacts/$deployment'...\nNote: switching to '$commit'.",
        command:
            'git clone --depth=1 -b ${app['git_branch']} https://git.example.com/$repository.git /artifacts/$deployment',
        type: 'stderr',
        hidden: true,
      ),
    ]);
    if (pack == 'nixpacks') {
      lines.addAll([
        const _Line(3200, 'Generating nixpacks configuration with: nixpacks plan -f toml /artifacts'),
        const _Line(3600, 'Found application type: node.'),
        const _Line(
          3900,
          '╔══════════ Nixpacks v1.40.0 ══════════╗\n'
          '║ setup      │ nodejs_22, npm-9_x      ║\n'
          '║ install    │ npm ci                  ║\n'
          '║ build      │ npm run build           ║\n'
          '║ start      │ npm run start           ║\n'
          '╚══════════════════════════════════════╝',
          hidden: true,
        ),
      ]);
    }
    lines.add(const _Line(4300, 'Building docker image started.'));
    lines.add(const _Line(4500, 'To check the current progress, click on Show Debug Logs.'));
    if (failure == 'build') {
      lines.addAll([
        const _Line(
          5600,
          '#9 [4/7] RUN npm ci\n#9 8.412 added 812 packages in 8s\n#9 DONE 8.9s',
          command: 'docker build --network host -f /artifacts/Dockerfile --progress plain .',
          type: 'stderr',
          hidden: true,
        ),
        const _Line(
          7200,
          '#10 [5/7] RUN npm run build\n'
          '#10 0.611 > newsletter@2.4.0 build\n'
          '#10 0.611 > tsc --noEmit && vite build\n'
          "#10 6.204 src/templates/welcome.tsx(42,18): error TS2339: Property 'firstName' does not exist on type 'Subscriber'.\n"
          "#10 6.207 src/queue/send.ts(17,5): error TS2322: Type 'string | undefined' is not assignable to type 'string'.\n"
          '#10 ERROR: process "/bin/bash -ol pipefail -c npm run build" did not complete successfully: exit code: 2',
          type: 'stderr',
          hidden: true,
        ),
        const _Line(
          7900,
          "Error: src/templates/welcome.tsx(42,18): error TS2339: Property 'firstName' does not exist on type 'Subscriber'.\n"
          "src/queue/send.ts(17,5): error TS2322: Type 'string | undefined' is not assignable to type 'string'.\n"
          'ERROR: failed to solve: process "/bin/bash -ol pipefail -c npm run build" did not complete successfully: exit code: 2',
          type: 'stderr',
        ),
        const _Line(8300, 'Deployment failed. Removing the new version of your application.', type: 'stderr'),
      ]);
      return lines;
    }
    lines.addAll([
      const _Line(
        5600,
        '#7 [3/6] RUN npm ci\n#7 6.120 added 641 packages in 6s\n#7 DONE 6.4s',
        command: 'docker build --network host -f /artifacts/Dockerfile --progress plain .',
        type: 'stderr',
        hidden: true,
      ),
      const _Line(
        6800,
        '#8 [4/6] RUN npm run build\n#8 4.882 ✓ 312 modules transformed.\n#8 5.307 ✓ built in 4.71s\n#8 DONE 5.6s',
        type: 'stderr',
        hidden: true,
      ),
      _Line(
        7600,
        '#11 exporting to image\n#11 naming to docker.io/library/$uuid:$short done\n#11 DONE 0.9s',
        type: 'stderr',
        hidden: true,
      ),
      const _Line(7900, 'Building docker image completed.'),
    ]);
  }
  final checked = app['health_check_enabled'] == true;
  lines.addAll([
    const _Line(8200, '----------------------------------------'),
    const _Line(8300, 'Rolling update started.'),
    _Line(
      8700,
      ' Container $uuid-142233445566  Started',
      command: 'docker compose --project-name $uuid -f /artifacts/docker-compose.yaml up -d',
      type: 'stderr',
      hidden: true,
    ),
    const _Line(8900, 'New container started.'),
  ]);
  if (checked) {
    lines.addAll([
      const _Line(9100, 'Custom healthcheck found in Dockerfile or settings.'),
      const _Line(9200, 'Waiting for healthcheck to pass on the new container.'),
      if (failure == 'health') ...[
        const _Line(9900, 'Attempt 10 of 10 | Healthcheck status: "unhealthy"', type: 'stderr'),
        const _Line(10100, 'New container is not healthy, rolling back to the old container.', type: 'stderr'),
      ] else
        const _Line(9800, 'Attempt 1 of 10 | Healthcheck status: "healthy"'),
    ]);
  }
  if (failure == null) {
    lines.addAll(const [
      _Line(9900, 'New container is healthy.'),
      _Line(10000, 'Removing old containers.'),
      _Line(10100, 'Rolling update completed.'),
    ]);
  }
  return lines;
}

/// Stops containers after a moment: an application, database or part of a service.
void stopLater(Store store, Iterable<Row> parts) {
  for (final part in parts) {
    store.after(const Duration(seconds: 2), () {
      part['status'] = 'exited';
      store.touch(part);
    });
  }
}

/// Starts or restarts containers that need no build.
void startLater(Store store, Iterable<Row> parts, {bool restart = false}) {
  for (final part in parts) {
    store.after(const Duration(milliseconds: 600), () {
      part['status'] = restart ? 'restarting:unknown' : 'starting:unknown';
      store.touch(part);
    });
    store.after(const Duration(milliseconds: 3500), () {
      part['status'] = 'running:healthy';
      part['started_at'] = store.now;
      part['last_online_at'] = rawStamp(DateTime.now());
      store.touch(part);
    });
  }
}

List<Row> partsOf(Row service) => [...subApps(service), ...subDatabases(service)];
