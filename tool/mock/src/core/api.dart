import 'dart:async';
import 'dart:convert';

import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'routes.dart';
import 'store.dart';

typedef Handler = FutureOr<Object?> Function(Ctx c);

/// A response the handler gives up with, for example a 404 or a 422.
class ApiError implements Exception {
  ApiError(this.status, this.body);

  ApiError.message(this.status, String message) : body = {'message': message};

  ApiError.invalid(Map<String, Object?> errors)
    : status = 422,
      body = {'message': 'Validation failed.', 'errors': errors};

  final int status;
  final Object? body;

  @override
  String toString() => 'ApiError($status, $body)';
}

/// An access token of the pretend server.
class MockToken {
  const MockToken(this.id, this.name, this.abilities);

  final int id;
  final String name;
  final Set<String> abilities;

  /// Like Coolify, `root` passes every check.
  bool can(String ability) => abilities.contains('root') || abilities.contains(ability);
}

const mockTokens = <String, MockToken>{
  '1|mock-root': MockToken(1, 'Root token', {'root'}),
  '2|mock-read': MockToken(2, 'Read-only token', {'read'}),
  '3|mock-noread-sensitive': MockToken(3, 'Deploy token', {'read', 'write', 'deploy'}),
};

const _noToken = MockToken(0, '', {});

/// One request, with the store and the helpers that handlers need.
class Ctx {
  Ctx(this.store, this.request, this.params, this.token, this.rawBody) : body = _decode(rawBody);

  final Store store;
  final Request request;
  final Map<String, String> params;
  final MockToken token;
  final String rawBody;

  /// The JSON object of the request body, or empty.
  final Map<String, Object?> body;

  static Map<String, Object?> _decode(String raw) {
    if (raw.trim().isEmpty) return {};
    try {
      final value = jsonDecode(raw);
      return value is Map<String, Object?> ? value : {};
    } on FormatException {
      return {};
    }
  }

  /// Whether secrets are in the answer: `read:sensitive` or `root`.
  bool get sensitive => token.can('read:sensitive');

  String p(String name) => params[name] ?? '';

  /// A query parameter; empty counts as missing.
  String? q(String name) {
    final value = request.url.queryParameters[name];
    return value == null || value.isEmpty ? null : value;
  }

  /// Laravel's `$request->input()`: the body first, then the query.
  Object? input(String name) => body.containsKey(name) ? body[name] : request.url.queryParameters[name];

  bool has(String name) => body.containsKey(name);

  bool filled(String name) {
    final value = input(name);
    return value != null && !(value is String && value.trim().isEmpty);
  }

  /// Laravel's `$request->boolean()`.
  bool boolean(String name, [bool fallback = false]) {
    final value = input(name);
    if (value == null) return fallback;
    return value == true || value == 1 || const {'1', 'true', 'on', 'yes'}.contains('$value'.toLowerCase());
  }

  Response json(Object? data, [int status = 200]) => jsonResponse(data, status);

  Never fail(int status, String message) => throw ApiError.message(status, message);

  /// Coolify's `validateIncomingRequest()`: a write needs a JSON body that is not empty.
  void requireJson() {
    String? error;
    if (!(request.headers['content-type'] ?? '').contains('json')) {
      error = 'Content-Type must be application/json.';
    } else {
      try {
        final value = jsonDecode(rawBody);
        if (value is! Map && value is! List) error = 'Invalid JSON.';
        if (value is Map && value.isEmpty || value is List && value.isEmpty) {
          error = 'Empty JSON.';
        }
      } on FormatException {
        error = 'Invalid JSON.';
      }
    }
    if (error != null) {
      throw ApiError(400, {'message': 'Invalid request.', 'error': error});
    }
  }

  /// Coolify's `deployAbilityForbiddenResponse()`.
  void requireDeploy(String reason) {
    if (!token.can('deploy')) {
      fail(403, 'Missing required permissions: deploy. $reason');
    }
  }

  /// The check behind `instant_deploy`.
  void requireInstantDeploy() {
    if (boolean('instant_deploy') && !token.can('deploy')) {
      fail(403, 'Missing required permissions: deploy');
    }
  }

  void audit(String event, {String? type, Row? resource, String? name}) {
    store.audit(
      event,
      resourceType: type,
      resourceUuid: resource?['uuid'] as String?,
      resourceName: name ?? resource?['name'] as String?,
      tokenId: token.id,
      tokenName: token.name,
    );
  }
}

Response jsonResponse(Object? data, [int status = 200, Map<String, String> headers = const {}]) => Response(
  status,
  body: jsonEncode(data, toEncodable: (value) => '$value'),
  headers: {'content-type': 'application/json', ...headers},
);

/// The handlers of every route, by `METHOD path` with the path relative to /api/v1.
class Api {
  final Map<String, Handler> handlers = {};

  void on(String method, String path, Handler handler) {
    final key = '$method /api/v1$path';
    assert(!handlers.containsKey(key), '$key is registered twice');
    handlers[key] = handler;
  }

  void onRoot(String method, String path, Handler handler) => handlers['$method /api$path'] = handler;

  void get(String path, Handler handler) => on('GET', path, handler);
  void post(String path, Handler handler) => on('POST', path, handler);
  void put(String path, Handler handler) => on('PUT', path, handler);
  void patch(String path, Handler handler) => on('PATCH', path, handler);
  void delete(String path, Handler handler) => on('DELETE', path, handler);

  /// Builds the router in the order of [apiRoutes], as Laravel matches the first route.
  Router build(Store store) {
    final known = {for (final route in apiRoutes) route.key};
    final missing = known.difference(handlers.keys.toSet());
    final extra = handlers.keys.toSet().difference(known);
    if (missing.isNotEmpty || extra.isNotEmpty) {
      throw StateError('No handler: $missing. No such route: $extra.');
    }
    final router = Router(
      notFoundHandler: (_) => jsonResponse({'message': 'Not found.', 'docs': 'https://coolify.io/docs'}, 404),
    );
    for (final route in apiRoutes) {
      final path = route.path.replaceAllMapped(
        RegExp(r'\{(\w+)\}'),
        (m) => switch (m[1]) {
          'resource_type' => '<resource_type|applications|services|databases>',
          'activity_id' => '<activity_id|[0-9]+>',
          final name => '<$name>',
        },
      );
      router.add(route.method, path, (Request request) => _run(store, route, handlers[route.key]!, request));
    }
    return router;
  }

  Future<Response> _run(Store store, ApiRoute route, Handler handler, Request request) async {
    try {
      var token = _noToken;
      if (route.needsToken) {
        final header = request.headers['authorization'] ?? '';
        final found = header.startsWith('Bearer ') ? mockTokens[header.substring(7).trim()] : null;
        if (found == null) {
          return jsonResponse({'message': 'Unauthenticated.'}, 401);
        }
        token = found;
        if (!store.apiEnabled && !route.path.startsWith('/api/v1/mcp')) {
          return jsonResponse({'success': true, 'message': 'API is disabled.'}, 403);
        }
        for (final middleware in route.abilities) {
          final any = middleware.split(',');
          if (!any.any(token.can)) {
            return jsonResponse({'message': 'Missing required permissions: ${any.join(', ')}'}, 403);
          }
        }
      }
      final params = {for (final entry in request.params.entries) entry.key: Uri.decodeComponent(entry.value)};
      final raw = await request.readAsString(latin1);
      final c = Ctx(store, request, params, token, _utf8OrRaw(raw));
      final result = await handler(c);
      return result is Response ? result : jsonResponse(result);
    } on ApiError catch (e) {
      return jsonResponse(e.body, e.status);
    } catch (e, stack) {
      // ignore: avoid_print
      print('${route.key} failed: $e\n$stack');
      return jsonResponse({'message': 'Server Error'}, 500);
    }
  }

  /// Uploads are not UTF-8, so the body is read as bytes and decoded when it can be.
  static String _utf8OrRaw(String raw) {
    try {
      return utf8.decode(latin1.encode(raw));
    } on FormatException {
      return raw;
    }
  }
}
