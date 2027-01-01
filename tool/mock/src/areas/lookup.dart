import '../core/api.dart';
import '../core/serialize.dart';
import '../core/store.dart';

/// The three kinds of resources, for the sections they share.
enum Kind {
  application('applications', 'Application'),
  database('databases', 'Database'),
  service('services', 'Service');

  const Kind(this.path, this.label);

  final String path;
  final String label;

  List<Row> rows(Store store) => switch (this) {
    application => store.applications,
    database => store.databases,
    service => store.services,
  };

  static Kind of(String path) => values.firstWhere((kind) => kind.path == path);
}

/// The resource of the `{uuid}` in the path, or a 404.
Row findResource(Ctx c, Kind kind) =>
    c.store.find(kind.rows(c.store), c.p('uuid')) ?? c.fail(404, '${kind.label} not found.');

Row findApplication(Ctx c) => findResource(c, Kind.application);
Row findDatabase(Ctx c) => findResource(c, Kind.database);
Row findService(Ctx c) => findResource(c, Kind.service);

Row findServer(Ctx c, [String param = 'uuid']) =>
    c.store.find(c.store.servers, c.p(param)) ?? c.fail(404, 'Server not found.');

Row findProject(Ctx c) => c.store.find(c.store.projects, c.p('uuid')) ?? c.fail(404, 'Project not found.');

/// By uuid first, then by name.
Row findEnvironment(Ctx c, Row project, [String? nameOrUuid]) {
  final wanted = nameOrUuid ?? c.p('environment_name_or_uuid');
  final all = environmentsOf(c.store, project);
  return c.store.find(all, wanted) ??
      all.where((row) => row['name'] == wanted).firstOrNull ??
      c.fail(404, 'Environment not found.');
}

List<Row> environmentsOf(Store store, Row project) => [
  for (final row in store.environments)
    if (row['project_id'] == project['id']) row,
];

List<Row> resourcesOfServer(Store store, Row server) => [
  for (final row in store.resources)
    if (store.serverOf(row) == server) row,
];

/// Where a new resource goes: checks project, environment, server and destination.
({Row environment, Row destination}) findPlace(Ctx c, {int missingEnvironmentStatus = 404}) {
  if (!c.filled('environment_uuid') && !c.filled('environment_name')) {
    c.fail(422, 'You need to provide at least one of environment_name or environment_uuid.');
  }
  final store = c.store;
  final project = store.find(store.projects, c.body['project_uuid'] as String?) ?? c.fail(404, 'Project not found.');
  final all = environmentsOf(store, project);
  final environment =
      all.where((row) => row['name'] == c.body['environment_name']).firstOrNull ??
      store.find(all, c.body['environment_uuid'] as String?) ??
      c.fail(
        missingEnvironmentStatus,
        missingEnvironmentStatus == 404
            ? 'Environment not found.'
            : 'You need to provide a valid environment_name or environment_uuid.',
      );
  final server = store.find(store.servers, c.body['server_uuid'] as String?) ?? c.fail(404, 'Server not found.');
  if ((server['settings']! as Row)['server_role'] == 'build') {
    throw ApiError.invalid({
      'server_uuid': ['The specified server is configured as a build server and cannot host resources.'],
    });
  }
  final destinations = [
    for (final row in store.destinations)
      if (row['server_id'] == server['id']) row,
  ];
  if (destinations.isEmpty) c.fail(400, 'Server has no destinations.');
  var destination = destinations.first;
  if (destinations.length > 1) {
    if (!c.has('destination_uuid')) {
      c.fail(400, 'Server has multiple destinations and you do not set destination_uuid.');
    }
    destination =
        store.find(destinations, c.body['destination_uuid'] as String?) ??
        (throw ApiError.invalid({
          'destination_uuid': ['Provided destination_uuid does not belong to the specified server.'],
        }));
  }
  return (environment: environment, destination: destination);
}

/// The host of every domain of a resource.
Set<String> hostsOf(Row resource) => {
  for (final row in resource.containsKey('_applications') ? subApps(resource) : [resource])
    for (final url in '${row['fqdn'] ?? ''}'.split(','))
      if ((Uri.tryParse(url.trim())?.host ?? '').isNotEmpty) Uri.parse(url.trim()).host,
};

/// The 409 for a domain that another resource has.
void checkDomains(Ctx c, String? domains, {Row? except}) {
  if (domains == null || domains.trim().isEmpty) return;
  final urls = domains.split(',').map((url) => url.trim());
  for (final url in urls) {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.scheme.startsWith('http') || uri.host.isEmpty) {
      throw ApiError.invalid({
        'domains': ['Invalid URL: $url'],
      });
    }
  }
  if (c.boolean('force_domain_override')) return;
  final conflicts = <Row>[];
  for (final url in urls) {
    final host = Uri.parse(url).host;
    for (final other in c.store.applications.followedBy(c.store.services)) {
      if (other == except || !hostsOf(other).contains(host)) continue;
      conflicts.add({
        'domain': host,
        'resource_name': other['name'],
        'resource_uuid': other['uuid'],
        'resource_type': typeOf(other),
        'message': "Domain $host is already in use by ${typeOf(other)} '${other['name']}'",
      });
    }
  }
  if (conflicts.isNotEmpty) {
    throw ApiError(409, {
      'message': 'Domain conflicts detected. Use force_domain_override=true to proceed.',
      'conflicts': conflicts,
      'warning': 'Using the same domain for multiple resources can cause routing conflicts and unpredictable behavior.',
    });
  }
}

/// Takes a resource away with everything that belongs to it.
void removeResource(Store store, Row resource) {
  store.applications.remove(resource);
  store.databases.remove(resource);
  store.services.remove(resource);
  store.deployments.removeWhere((row) => row['_application'] == resource);
}
