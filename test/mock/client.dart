import 'dart:convert';
import 'dart:io';

import '../../tool/mock/mock_coolify.dart';

typedef Answer = ({int status, Object? body, HttpHeaders headers});

/// A small client for the tests of the pretend server.
class Client {
  Client(this.mock, [this.token = MockCoolify.rootToken]);

  final MockCoolify mock;
  final String? token;

  /// [path] is relative to `/api/v1`, or starts with `/api/`.
  Future<Answer> call(String method, String path, {Object? body, String? raw, String type = 'application/json'}) async {
    final http = HttpClient();
    try {
      final full = path.startsWith('/api/') ? path : '/api/v1$path';
      final request = await http.openUrl(method, Uri.parse('${mock.url}$full'));
      if (token != null) request.headers.set('authorization', 'Bearer $token');
      if (body != null || raw != null) {
        request.headers.set('content-type', type);
        request.add(utf8.encode(raw ?? jsonEncode(body)));
      }
      final response = await request.close();
      final text = await utf8.decodeStream(response);
      final json = response.headers.contentType?.mimeType == 'application/json';
      return (status: response.statusCode, body: json ? jsonDecode(text) : text, headers: response.headers);
    } finally {
      http.close(force: true);
    }
  }

  Future<Answer> get(String path) => call('GET', path);
  Future<Answer> post(String path, [Object? body]) => call('POST', path, body: body);
  Future<Answer> patch(String path, Object body) => call('PATCH', path, body: body);
  Future<Answer> delete(String path) => call('DELETE', path);

  /// Asks again until [done] says so, at most ten seconds.
  Future<Map<String, Object?>> until(String path, bool Function(Map<String, Object?> body) done) async {
    final end = DateTime.now().add(const Duration(seconds: 10));
    while (true) {
      final body = (await get(path)).body! as Map<String, Object?>;
      if (done(body)) return body;
      if (DateTime.now().isAfter(end)) throw StateError('Still $body');
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }
}
