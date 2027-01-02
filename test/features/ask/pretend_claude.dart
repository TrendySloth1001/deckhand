import 'dart:convert';
import 'dart:io';

typedef Json = Map<String, dynamic>;

/// Speaks like the Messages API, on this computer only. Each request gets the next of [answers].
class PretendClaude {
  PretendClaude._(this._server);
  final HttpServer _server;
  final answers = <Object>[];
  final requests = <Json>[];
  final headers = <Map<String, String>>[];
  final paths = <String>[];
  String get url => 'http://127.0.0.1:${_server.port}';

  static Future<PretendClaude> start() async {
    final c = PretendClaude._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    c._server.listen(c._answer);
    return c;
  }

  Future<void> stop() => _server.close(force: true);

  Future<void> _answer(HttpRequest r) async {
    paths.add('${r.method} ${r.uri.path}');
    final h = <String, String>{};
    r.headers.forEach((k, v) => h[k] = v.join(','));
    headers.add(h);
    final body = await utf8.decodeStream(r);
    if (r.method == 'GET') {
      if (h['x-api-key']!.contains('wrong')) {
        r.response
          ..statusCode = 401
          ..write(
            jsonEncode({
              'type': 'error',
              'error': {'type': 'authentication_error', 'message': 'invalid x-api-key'},
            }),
          );
      } else {
        r.response.write('{"id":"x"}');
      }
      return r.response.close();
    }
    requests.add(jsonDecode(body) as Json);
    final a = answers.removeAt(0);
    if (a is int) {
      r.response
        ..statusCode = a
        ..write(
          jsonEncode({
            'type': 'error',
            'error': {'type': 'x', 'message': 'secret words'},
          }),
        );
      return r.response.close();
    }
    if (a is Duration) {
      await Future<void>.delayed(a);
      return r.response.close();
    }
    r.response.headers.contentType = ContentType('text', 'event-stream', charset: 'utf-8');
    for (final e in a as List<Json>) {
      r.response.write('event: ${e['type']}\ndata: ${jsonEncode(e)}\n\n');
    }
    await r.response.close();
  }
}

/// A stream with thinking in it, and every text in two pieces.
List<Json> stream(List<Json> blocks, String stop, {bool end = true}) => [
  {
    'type': 'message_start',
    'message': {
      'usage': {
        'input_tokens': 1000,
        'cache_creation_input_tokens': 2000,
        'cache_read_input_tokens': 5000,
        'output_tokens': 1,
      },
    },
  },
  {'type': 'ping'},
  {
    'type': 'content_block_start',
    'index': 0,
    'content_block': {'type': 'thinking', 'thinking': '', 'signature': ''},
  },
  {
    'type': 'content_block_delta',
    'index': 0,
    'delta': {'type': 'thinking_delta', 'thinking': ''},
  },
  {
    'type': 'content_block_delta',
    'index': 0,
    'delta': {'type': 'signature_delta', 'signature': 'signed'},
  },
  {'type': 'content_block_stop', 'index': 0},
  for (final (i, b) in blocks.indexed) ...[
    {
      'type': 'content_block_start',
      'index': i + 1,
      'content_block': b['type'] == 'text' ? {'type': 'text', 'text': ''} : {...b, 'input': <String, dynamic>{}},
    },
    for (final part in _halves(
      b['type'] == 'text' ? b['text'] as String : (b['raw'] as String? ?? jsonEncode(b['input'])),
    ))
      {
        'type': 'content_block_delta',
        'index': i + 1,
        'delta': b['type'] == 'text'
            ? {'type': 'text_delta', 'text': part}
            : {'type': 'input_json_delta', 'partial_json': part},
      },
    {'type': 'content_block_stop', 'index': i + 1},
  ],
  if (end) ...[
    {
      'type': 'message_delta',
      'delta': {'stop_reason': stop},
      'usage': {'output_tokens': 500},
    },
    {'type': 'message_stop'},
  ],
];

List<String> _halves(String s) => [s.substring(0, s.length ~/ 2), s.substring(s.length ~/ 2)];

int _n = 0;
List<Json> uses(List<(String, Json)> checks) => stream([
  for (final (name, input) in checks) {'type': 'tool_use', 'id': 'toolu_${_n++}', 'name': name, 'input': input},
], 'tool_use');

List<Json> says(Json answer) => stream([
  {'type': 'text', 'text': jsonEncode(answer)},
], 'end_turn');

Json answer({
  String title = 'The build script is missing',
  List<(String, int)> evidence = const [],
  List<String> links = const [],
}) => {
  'title': title,
  'cause': 'The last change took the build script out of package.json, so the build has nothing to run.',
  'sureness': 'sure',
  'evidence': [
    for (final (s, l) in evidence) {'source': s, 'line': l},
  ],
  'figures': [
    {'label': 'Storefront', 'value': '1.2 GB', 'share': 82},
    {'label': 'Newsletter', 'value': '300 MB', 'share': 20},
  ],
  'links': links,
  'next': ['How do I prevent this?'],
  'steps': ['Put the build script back in package.json and push it.', 'Open the app here and tap Redeploy.'],
};
