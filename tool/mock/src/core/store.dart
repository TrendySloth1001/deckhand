import 'dart:async';
import 'dart:math';

/// One database row. Keys that start with `_` are relations and bookkeeping of the
/// pretend server; they never leave it.
typedef Row = Map<String, Object?>;

/// A timestamp as Laravel writes it for a date column: `2027-01-01T10:00:00.000000Z`.
String stamp(DateTime time) {
  final iso = time.toUtc().toIso8601String().split('.').first;
  final micros = time.toUtc().microsecond + time.toUtc().millisecond * 1000;
  return '${iso.replaceAll('Z', '')}.${'$micros'.padLeft(6, '0')}Z';
}

/// A timestamp as Carbon's `toIso8601String()` writes it: `2027-01-01T10:00:00+00:00`.
String isoStamp(DateTime time) => '${time.toUtc().toIso8601String().split('.').first.replaceAll('Z', '')}+00:00';

/// A column without a date cast: `2027-01-01 10:00:00`, in UTC but without saying so.
String rawStamp(DateTime time) => time.toUtc().toIso8601String().split('.').first.replaceAll('T', ' ');

/// A readable id with the length of a real one, for the made-up data.
String uid(String name) => name.padRight(24, '0').substring(0, 24);

/// All state of one pretend server.
class Store {
  Store({this.speed = 1});

  /// How much faster than normal deployments and status changes run.
  final double speed;

  final Random random = Random();
  final Set<Timer> _timers = {};
  int _nextId = 1000;

  bool apiEnabled = true;
  bool mcpEnabled = false;

  late final Row team;
  final List<Row> members = [];
  final List<Row> servers = [];
  final List<Row> destinations = [];
  final List<Row> projects = [];
  final List<Row> environments = [];
  final List<Row> applications = [];
  final List<Row> databases = [];
  final List<Row> services = [];
  final List<Row> deployments = [];
  final List<Row> tags = [];
  final List<Row> keys = [];
  final List<Row> s3Storages = [];
  final List<Row> githubApps = [];
  final List<Row> gitlabApps = [];
  final List<Row> giteaApps = [];
  final List<Row> cloudTokens = [];
  final List<Row> cloudInitScripts = [];
  final List<Row> integrationTokens = [];
  final List<Row> dnsZones = [];
  final List<Row> sharedEnvs = [];
  final List<Row> imports = [];
  final List<Row> auditEvents = [];
  final Map<String, Row> notifications = {};
  final Row emailSettings = {};

  int nextId() => _nextId++;

  /// A public id as Coolify makes them: 24 lowercase letters and digits.
  String newUuid() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return [for (var i = 0; i < 24; i++) chars[random.nextInt(i == 0 ? 26 : chars.length)]].join();
  }

  String get now => stamp(DateTime.now());

  /// The id and dates of a new row.
  Row base([String? uuid]) => {'id': nextId(), 'uuid': uuid ?? newUuid(), 'created_at': now, 'updated_at': now};

  void touch(Row row) => row['updated_at'] = now;

  /// Runs [action] later, sped up by [speed], until the server stops. Timers live in the
  /// root zone so that a widget test's fake clock does not hold them.
  void after(Duration delay, void Function() action) {
    late final Timer timer;
    timer = Zone.root.createTimer(Duration(microseconds: (delay.inMicroseconds / speed).round()), () {
      _timers.remove(timer);
      action();
    });
    _timers.add(timer);
  }

  void dispose() {
    for (final timer in _timers) {
      timer.cancel();
    }
    _timers.clear();
  }

  Row? find(List<Row> rows, String? uuid) => rows.where((row) => row['uuid'] == uuid).firstOrNull;

  Row? byId(List<Row> rows, Object? id) => rows.where((row) => row['id'] == id).firstOrNull;

  Row environmentOf(Row resource) => byId(environments, resource['environment_id'])!;

  Row projectOf(Row resource) => byId(projects, environmentOf(resource)['project_id'])!;

  Row destinationOf(Row resource) => byId(destinations, resource['destination_id'])!;

  Row serverOf(Row resource) => byId(servers, destinationOf(resource)['server_id'])!;

  bool isFunctional(Row server) {
    final settings = server['settings']! as Row;
    return settings['is_reachable'] == true && settings['is_usable'] == true;
  }

  Iterable<Row> get resources => applications.followedBy(services).followedBy(databases);

  void audit(
    String event, {
    String? resourceType,
    String? resourceUuid,
    String? resourceName,
    int? tokenId,
    String? tokenName,
    DateTime? at,
    String level = 'info',
    Row extra = const {},
  }) {
    final parts = event.split('.');
    auditEvents.insert(0, {
      'id': nextId(),
      'team_id': team['id'],
      'event': event,
      'source': parts.first,
      'action': parts.last,
      'level': level,
      'actor_type': 'user',
      'actor_id': members.first['id'],
      'actor_name': members.first['name'],
      'resource_type': resourceType,
      'resource_uuid': resourceUuid,
      'resource_name': resourceName,
      'description': null,
      'created_at': stamp(at ?? DateTime.now()),
      'actor_email': members.first['email'],
      'actor_token_id': tokenId,
      'actor_token_name': tokenName,
      'metadata': <String, Object?>{},
      'changes': null,
      'ip_address': '192.0.2.77',
      'user_agent': tokenId == null ? 'Mozilla/5.0' : 'Dart/3.10 (dart:io)',
      ...extra,
    });
  }
}
