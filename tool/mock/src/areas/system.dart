import 'package:shelf/shelf.dart';

import '../core/api.dart';
import '../core/serialize.dart';
import '../core/store.dart';
import '../core/validate.dart';

const mockVersion = '4.1.2';

/// Health, version, the API switch, teams, the audit log and the list of everything.
void registerSystem(Api api) {
  Response text(String body) => Response.ok(body, headers: {'content-type': 'text/html; charset=UTF-8'});
  Response postRequired(Ctx c) =>
      jsonResponse({'message': 'This endpoint has changed to a POST request.'}, 405, {'allow': 'POST'});

  api.onRoot('GET', '/health', (_) => text('OK'));
  api.get('/health', (_) => text('OK'));
  api.get('/version', (_) => text(mockVersion));
  api.onRoot('POST', '/feedback', (c) {
    validate(c.body, {'content': 'required|string|min:10|max:2000'}, plainMessages: true);
    return {'message': 'Feedback sent.'};
  });

  for (final path in [
    '/disable',
    '/deploy',
    '/servers/{uuid}/validate',
    for (final kind in ['applications', 'databases', 'services'])
      for (final action in ['start', 'restart', 'stop']) '/$kind/{uuid}/$action',
    for (final action in ['start', 'restart', 'stop']) '/services/{uuid}/applications/{app_uuid}/$action',
  ]) {
    api.get(path, postRequired);
  }

  api.post('/disable', (c) {
    c.store.apiEnabled = false;
    c.audit('api.instance.disabled');
    return {'message': 'API disabled.'};
  });
  api.post('/mcp/enable', (c) {
    c.store.mcpEnabled = true;
    c.audit('api.mcp.enabled');
    return {'message': 'MCP server enabled.'};
  });
  api.post('/mcp/disable', (c) {
    c.store.mcpEnabled = false;
    c.audit('api.mcp.disabled');
    return {'message': 'MCP server disabled.'};
  });

  api.post('/sentinel/push', _sentinelPush);
  api.get('/audit-events', _auditEvents);
  api.get(
    '/resources',
    (c) => [
      for (final row in c.store.applications) {...applicationJson(c, row), 'type': 'application'},
      for (final row in c.store.services) {...serviceJson(c, row), 'type': 'service'},
      for (final row in c.store.databases) {...databaseJson(c, row), 'type': row['database_type']},
    ],
  );
  _teams(api);
}

Object? _sentinelPush(Ctx c) {
  final token = (c.request.headers['authorization'] ?? '').replaceFirst('Bearer ', '');
  if (token.isEmpty) c.fail(401, 'Unauthorized');
  final server =
      c.store.servers.where((row) => (row['settings']! as Row)['sentinel_token'] == token).firstOrNull ??
      c.fail(401, 'Invalid token');
  if (!c.store.isFunctional(server)) c.fail(401, 'Server is not functional');
  if (c.body['containers'] is! List) {
    throw ApiError.invalid({
      'containers': ['The containers field must be present.'],
    });
  }
  server['sentinel_updated_at'] = rawStamp(DateTime.now());
  return {'message': 'ok'};
}

void _teams(Api api) {
  Row team(Ctx c) => clean(c.store.team);
  List<Row> members(Ctx c) => [for (final row in c.store.members) clean(row)];
  void checkId(Ctx c) {
    if (int.tryParse(c.p('id')) != c.store.team['id']) {
      c.fail(404, 'Team not found.');
    }
  }

  api.get('/teams', (c) => [team(c)]);
  api.get('/team', team);
  api.get('/teams/current', team);
  api.get('/team/members', members);
  api.get('/teams/current/members', members);
  api.get('/teams/{id}', (c) {
    checkId(c);
    return team(c);
  });
  api.get('/teams/{id}/members', (c) {
    checkId(c);
    return members(c);
  });
  api.patch('/team', (c) {
    const fields = ['is_build_server_fallback_enabled', 'scan_images_on_new_servers'];
    validate(c.body, {
      fields[0]: 'required_without:${fields[1]}|boolean',
      fields[1]: 'required_without:${fields[0]}|boolean',
    }, allowed: fields);
    c.store.team.addAll(c.body);
    c.store.touch(c.store.team);
    return team(c);
  });
}

const _auditSecrets = [
  'actor_email',
  'actor_token_id',
  'actor_token_name',
  'metadata',
  'changes',
  'ip_address',
  'user_agent',
];

Object? _auditEvents(Ctx c) {
  validate(c.request.url.queryParameters, {
    'per_page': 'integer|min:1|max:100',
    'page': 'integer|min:1',
    'search': 'string|max:255',
    'action': 'string|max:255',
    'source': 'in:all,ui,api,mcp,webhook,system,scheduler',
  }, plainMessages: true);
  final size = int.parse(c.q('per_page') ?? '25');
  final page = int.parse(c.q('page') ?? '1');
  final search = (c.q('search') ?? '').trim().toLowerCase();
  final action = c.q('action') ?? 'all';
  final source = c.q('source') ?? 'all';
  final found = [
    for (final row in c.store.auditEvents)
      if ((action == 'all' || row['action'] == action) &&
          (source == 'all' || row['source'] == source) &&
          (search.isEmpty ||
              [
                'event',
                'actor_name',
                'resource_name',
                'resource_uuid',
                'description',
                if (c.sensitive) ...['actor_email', 'ip_address'],
              ].any((key) => '${row[key] ?? ''}'.toLowerCase().contains(search))))
        row,
  ];
  final items = found.skip((page - 1) * size).take(size).toList();
  final pages = found.isEmpty ? 1 : (found.length / size).ceil();
  final path = c.request.requestedUri.replace(query: '').toString();
  final base = path.endsWith('?') ? path.substring(0, path.length - 1) : path;
  String? url(int number) => number < 1 || number > pages ? null : '$base?page=$number';
  // Laravel's paginator.
  return {
    'current_page': page,
    'data': [for (final row in items) clean(row, hide: c.sensitive ? const [] : _auditSecrets)],
    'first_page_url': url(1),
    'from': items.isEmpty ? null : (page - 1) * size + 1,
    'last_page': pages,
    'last_page_url': url(pages),
    'links': [
      {'url': url(page - 1), 'label': '&laquo; Previous', 'active': false},
      for (var i = 1; i <= pages; i++) {'url': url(i), 'label': '$i', 'active': i == page},
      {'url': url(page + 1), 'label': 'Next &raquo;', 'active': false},
    ],
    'next_page_url': url(page + 1),
    'path': base,
    'per_page': size,
    'prev_page_url': url(page - 1),
    'to': items.isEmpty ? null : (page - 1) * size + items.length,
    'total': found.length,
  };
}
