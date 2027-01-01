import '../core/deployments.dart';
import '../core/store.dart';

/// Past deployments, audit events and the findings of the image scanner.
void seedHistory(Store s) {
  final now = DateTime.now();
  Row app(String name) => s.find(s.applications, uid(name))!;
  void past(
    String name,
    Duration ago,
    String status, {
    String? uuid,
    String message = 'Update dependencies',
    bool restart = false,
    int pullRequest = 0,
    int commit = 0,
  }) {
    final target = app(name);
    final sha = '${target['git_commit_sha']}';
    final row = newDeployment(
      s,
      target,
      at: now.subtract(ago),
      uuid: uuid == null ? null : uid(uuid),
      commit: commit == 0 ? sha : sha.replaceRange(0, 2, commit.toRadixString(16).padLeft(2, '0')),
      commitMessage: message,
      restartOnly: restart,
      pullRequestId: pullRequest,
      gitType: pullRequest == 0 ? null : 'github',
      isWebhook: !restart,
      isApi: restart,
    );
    finishInPast(s, row, status);
  }

  for (var i = 22; i > 0; i--) {
    past(
      'appstorefront',
      Duration(days: i, hours: i % 7),
      i % 9 == 0 ? 'cancelled-by-user' : 'finished',
      message: const [
        'Make the cart faster',
        'Fix the price of bundles',
        'Update dependencies',
        'Translate the order page',
      ][i % 4],
      commit: i + 16,
    );
  }
  past('appguides', const Duration(days: 20), 'finished');
  past('appreports', const Duration(days: 9), 'finished');
  past('applong', const Duration(days: 6), 'finished');
  past('appnewsletter', const Duration(days: 2), 'failed', commit: 18);
  past('appstorefront', const Duration(hours: 30), 'finished', pullRequest: 41, message: 'Try a new checkout button');
  past('appresizer', const Duration(hours: 26), 'finished');
  past('appcheckout', const Duration(hours: 20), 'failed', commit: 17);
  past('appcheckout', const Duration(hours: 19), 'finished', message: 'Raise the timeout of the payment call');
  past('appimporter', const Duration(hours: 9), 'finished');
  past('appstorefrontstaging', const Duration(hours: 5), 'finished');
  past(
    'appnewsletter',
    const Duration(hours: 3),
    'failed',
    uuid: 'deployfailed',
    message: 'Greet subscribers by their first name',
  );
  past(
    'appstorefront',
    const Duration(hours: 2),
    'finished',
    uuid: 'deployfinished',
    message: 'Show the delivery date on the order page',
  );
  past('appstorefront', const Duration(minutes: 40), 'finished', restart: true);
  _audit(s, now);
  _findings(s);
}

void _audit(Store s, DateTime now) {
  const events = [
    ('api.deployment.triggered', 'application', 'appstorefront'),
    ('ui.application.settings_updated', 'application', 'appcheckout'),
    ('webhook.deployment.triggered', 'application', 'appstorefrontstaging'),
    ('ui.scheduled_task.created', 'application', 'appstorefront'),
    ('api.application.env_updated', 'application', 'appcheckout'),
    ('scheduler.database.backup_failed', 'database', 'dbshoppostgres'),
    ('ui.database.backup_schedule_updated', 'database', 'dbshoppostgres'),
    ('ui.application.stopped', 'application', 'appguides'),
    ('system.server.unreachable', 'server', 'serveredge'),
    ('api.service.restarted', 'service', 'servicewiki'),
    ('ui.proxy.restarted', 'server', 'servermain'),
    ('mcp.application.restarted', 'application', 'appimporter'),
    ('ui.api_token.created', null, null),
  ];
  for (var i = 71; i >= 0; i--) {
    final (event, type, name) = events[i % events.length];
    final resource = name == null
        ? null
        : s.resources.followedBy(s.servers).firstWhere((row) => row['uuid'] == uid(name));
    final byPerson = event.startsWith('ui.') || event.startsWith('api.');
    final actor = s.members[i % s.members.length];
    s.audit(
      event,
      resourceType: type,
      resourceUuid: resource?['uuid'] as String?,
      resourceName: resource?['name'] as String?,
      at: now.subtract(Duration(hours: 4 * i + 1, minutes: i * 7 % 60)),
      level: event.endsWith('failed') || event.endsWith('unreachable') ? 'warning' : 'info',
      extra: {
        'actor_type': byPerson ? 'user' : 'system',
        'actor_id': byPerson ? actor['id'] : null,
        'actor_name': byPerson ? actor['name'] : null,
        'actor_email': byPerson ? actor['email'] : null,
        'actor_token_id': event.startsWith('api.') ? 1 : null,
        'actor_token_name': event.startsWith('api.') ? 'Root token' : null,
        'metadata': {'request_id': 'example-$i'},
        'changes': event.endsWith('updated')
            ? {
                'changed_fields': ['name', 'description'],
              }
            : null,
      },
    );
  }
}

void _findings(Store s) {
  Row finding(
    int number,
    String severity,
    String package,
    String version, {
    String? fixedIn,
    bool exploited = false,
    bool ignored = false,
    double? score,
  }) => {
    'id': 'EXAMPLE-2026-$number',
    'display_id': 'EXAMPLE-2026-$number',
    'aliases': ['EXAMPLE-ALIAS-$number'],
    'title': 'Made-up weakness in $package',
    'severity': severity,
    'package': package,
    'version': version,
    'package_type': package == 'openssl' ? 'deb' : 'npm',
    'fixed_in': fixedIn,
    'state': ignored
        ? 'ignored'
        : fixedIn == null
        ? 'no_fix'
        : 'fixed',
    'ignore': ignored
        ? {'reason': 'Not reachable from outside', 'expires_at': isoStamp(DateTime.utc(2027, 6)), 'team_wide': false}
        : null,
    'kev': exploited,
    'epss': exploited ? 0.91 : 0.012,
    'risk': exploited ? 88.5 : 4.2,
    'cvss_score': score,
    'advisory_url': 'https://advisories.example.com/$number',
  };
  s.find(s.applications, uid('appcheckout'))!['_findings'] = <Row>[
    finding(1001, 'critical', 'openssl', '3.0.11', fixedIn: '3.0.15', exploited: true, score: 9.8),
    finding(1002, 'high', 'body-reader', '1.19.0', fixedIn: '1.20.3', score: 7.5),
    finding(1003, 'high', 'path-match', '0.1.7', fixedIn: '0.1.12', score: 7.5),
    finding(1004, 'medium', 'cookie-box', '0.4.2', score: 5.3),
    finding(1005, 'low', 'debug-print', '2.6.8', ignored: true, score: 3.1),
  ];
  s.find(s.applications, uid('appstorefront'))!['_findings'] = <Row>[
    finding(1006, 'medium', 'image-tools', '0.32.0', fixedIn: '0.33.5', score: 6.1),
    finding(1007, 'unknown', 'left-margin', '1.3.0'),
  ];
  s.find(s.databases, uid('dbshoppostgres'))!['_findings'] = <Row>[
    finding(1008, 'high', 'openssl', '3.3.1', score: 7.4),
  ];
  s.find(s.services, uid('servicewiki'))!['_findings'] = <Row>[
    finding(1009, 'high', 'markdown-view', '4.0.0', fixedIn: '4.0.10', score: 8.1),
  ];
}
