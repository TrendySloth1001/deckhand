import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';

/// Dollars for a million tokens. Only for showing an estimate; the real bill is in the Claude Console.
class ClaudeModel {
  const ClaudeModel(
    this.id,
    this.label,
    this.help, {
    required this.input,
    required this.cached,
    required this.output,
    this.fallback = true,
  });
  final String id, label, help;
  final double input, cached, output;

  /// Another model may take over when this one declines a question.
  final bool fallback;

  double cost(Json usage) {
    int n(String k) => usage.integer(k) ?? 0;
    return (n('input_tokens') * input +
            n('cache_creation_input_tokens') * input * 1.25 +
            n('cache_read_input_tokens') * cached +
            n('output_tokens') * output) /
        1e6;
  }
}

const claudeModels = [
  ClaudeModel(
    'claude-opus-5-6',
    'Opus 5.6',
    'The most careful. Often \$0.10 to \$0.25 a question.',
    input: 4,
    cached: 0.2,
    output: 20,
  ),
  ClaudeModel('claude-sonnet-5-6', 'Sonnet 5.6', 'About half the price of Opus.', input: 2, cached: 0.1, output: 10),
  ClaudeModel(
    'claude-haiku-5-5',
    'Haiku 5.5',
    'For simple questions. About a cent or less.',
    input: 0.1,
    cached: 0.01,
    output: 0.5,
    fallback: false,
  ),
];

ClaudeModel claudeModel(String? id) => claudeModels.where((m) => m.id == id).firstOrNull ?? claudeModels.first;

enum ClaudeErrorKind { offline, key, credit, limit, busy, tooLarge, refused, stopped, other }

/// In words that can be shown. It never holds the key or anything that was sent.
class ClaudeException extends FormatException {
  const ClaudeException(this.kind, String message, {this.again = false}) : super(message);
  final ClaudeErrorKind kind;

  /// Worth another try right away, by itself.
  final bool again;
  @override
  String toString() => message;
}

const _stopped = ClaudeException(ClaudeErrorKind.stopped, 'Stopped.');

/// Talks to the Claude API, and to nothing else.
class ClaudeClient {
  ClaudeClient(String key, {String address = 'https://api.anthropic.com'})
    : _dio = Dio(
        BaseOptions(
          baseUrl: address,
          connectTimeout: const Duration(seconds: 15),
          sendTimeout: const Duration(seconds: 60),
          // Between two pieces of an answer. While Claude thinks, a sign of life comes about every second.
          receiveTimeout: const Duration(seconds: 90),
          headers: {'x-api-key': key, 'anthropic-version': '2026-10-21'},
          // A redirect could carry the key to another address.
          followRedirects: false,
          validateStatus: (_) => true,
          responseType: ResponseType.stream,
        ),
      ) {
    _dio.httpClientAdapter = IOHttpClientAdapter(createHttpClient: HttpClient.new);
  }

  final Dio _dio;
  void close() => _dio.close(force: true);

  /// Asks whether the key works and may use this model. It costs nothing.
  Future<void> check(String model) async {
    final r = await _open(() => _dio.get<ResponseBody>('/v1/models/$model'));
    await _ok(r);
  }

  /// Sends one request and puts the streamed answer together, exactly as Claude sent it.
  Future<Json> send(Json body, {bool fallback = false, CancelToken? cancel}) async {
    final r = await _open(
      () => _dio.post<ResponseBody>(
        '/v1/messages',
        data: {...body, 'stream': true, if (fallback) 'fallbacks': 'default'},
        cancelToken: cancel,
        options: Options(headers: {if (fallback) 'anthropic-beta': 'server-side-fallback-2026-07-01'}),
      ),
    );
    await _ok(r);
    final message = MessageBuilder();
    try {
      await for (final line
          in r.stream
              .cast<List<int>>()
              .transform(utf8.decoder)
              .transform(const LineSplitter())
              .timeout(const Duration(minutes: 5))) {
        if (cancel?.isCancelled ?? false) throw _stopped;
        if (!line.startsWith('data:')) continue;
        final Object? event;
        try {
          event = jsonDecode(line.substring(5));
        } on FormatException {
          continue;
        }
        if (event is Map) message.add(Map<String, dynamic>.from(event));
      }
    } on ClaudeException {
      rethrow;
    } on FormatException {
      throw const ClaudeException(ClaudeErrorKind.other, "Claude's answer couldn't be read. Try again.");
    } catch (e) {
      throw _network(e);
    }
    return message.finish();
  }

  Future<ResponseBody> _open(Future<Response<ResponseBody>> Function() go) async {
    try {
      return (await go()).data!;
    } on FormatException {
      // dio's own message would hold the key that it couldn't put in a header.
      throw const ClaudeException(ClaudeErrorKind.key, "This doesn't look like a Claude API key.");
    } catch (e) {
      throw _network(e);
    }
  }

  ClaudeException _network(Object e) {
    if (e is DioException && e.type == DioExceptionType.cancel) return _stopped;
    if (e is DioException && e.error is FormatException) {
      return const ClaudeException(ClaudeErrorKind.key, "This doesn't look like a Claude API key.");
    }
    return const ClaudeException(
      ClaudeErrorKind.offline,
      "Claude couldn't be reached. Check the internet connection of this phone.",
    );
  }

  Future<void> _ok(ResponseBody r) async {
    if (r.statusCode == 200) return;
    Json error = const {};
    try {
      final text = await utf8.decodeStream(r.stream.cast<List<int>>()).timeout(const Duration(seconds: 15));
      error = (jsonDecode(text) as Map).cast<String, dynamic>().object('error') ?? const {};
    } catch (_) {
      // The status says enough.
    }
    throw claudeError(r.statusCode, error);
  }
}

/// Goes by the status and type. The wording can change, and could quote what was sent.
ClaudeException claudeError(int? status, Json error) {
  final type = error.str('type'), code = error.object('details')?.str('error_code');
  if (status == 401 || type == 'authentication_error') {
    return const ClaudeException(
      ClaudeErrorKind.key,
      "Claude doesn't accept this API key. It may have been deleted. Put a new one in Ask settings.",
    );
  }
  if (status == 402 || type == 'billing_error' || (error.str('message') ?? '').contains('credit balance')) {
    return const ClaudeException(
      ClaudeErrorKind.credit,
      'Your Claude account is out of credit. Add credit in the Claude Console, then try again.',
    );
  }
  if (code == 'enforced_spend_limit_reached') {
    return const ClaudeException(
      ClaudeErrorKind.credit,
      'The monthly spending limit of your Claude account is reached. You can change it in the Claude Console.',
    );
  }
  if (status == 403 || type == 'permission_error' || status == 404 || type == 'not_found_error') {
    return const ClaudeException(
      ClaudeErrorKind.key,
      "This API key can't use the chosen model. Choose another one in Ask settings.",
    );
  }
  if (status == 429 || type == 'rate_limit_error') {
    return const ClaudeException(ClaudeErrorKind.limit, 'Too many questions at once. Wait a minute, then try again.');
  }
  if (status == 413 || type == 'request_too_large') {
    return const ClaudeException(ClaudeErrorKind.tooLarge, 'This became too long. Start a new question.');
  }
  if ((status ?? 0) >= 500 || type == 'overloaded_error' || type == 'api_error' || type == 'timeout_error') {
    return const ClaudeException(
      ClaudeErrorKind.busy,
      'Claude is very busy right now. Try again in a few minutes.',
      again: true,
    );
  }
  return const ClaudeException(ClaudeErrorKind.other, "Claude couldn't take this question. Start a new one.");
}

/// Builds the whole message out of the pieces of a stream.
class MessageBuilder {
  final _blocks = <int, Json>{};
  final _input = <int, StringBuffer>{};
  Json _usage = {};
  String? _stop;
  bool _done = false;

  void add(Json e) {
    switch (e['type']) {
      case 'message_start':
        _usage = {...?e.object('message')?.object('usage')};
      case 'content_block_start':
        final i = e.integer('index')!;
        _blocks[i] = {...?e.object('content_block')};
        if (_blocks[i]!['type'] == 'tool_use') _input[i] = StringBuffer();
      case 'content_block_delta':
        final i = e.integer('index')!, d = e.object('delta') ?? const {}, b = _blocks[i];
        if (b == null) return;
        void append(String key) => b[key] = '${b[key] ?? ''}${d[key] ?? ''}';
        switch (d['type']) {
          case 'text_delta':
            append('text');
          case 'thinking_delta':
            append('thinking');
          case 'signature_delta':
            append('signature');
          case 'input_json_delta':
            _input[i]?.write(d['partial_json'] ?? '');
        }
      case 'message_delta':
        _stop = e.object('delta')?.str('stop_reason') ?? _stop;
        // These counts are totals, not additions.
        _usage.addAll({
          for (final x in (e.object('usage') ?? const {}).entries)
            if (x.value != null) x.key: x.value,
        });
      case 'message_stop':
        _done = true;
      case 'error':
        throw claudeError(null, e.object('error') ?? const {});
    }
  }

  Json finish() {
    if (!_done || _stop == null) {
      throw const ClaudeException(
        ClaudeErrorKind.offline,
        'The connection to Claude broke off. Try again.',
        again: true,
      );
    }
    final content = <Json>[];
    for (final i in _blocks.keys.toList()..sort()) {
      final b = _blocks[i]!;
      if (_input[i] case final raw?) {
        // Null marks input that can't be read, so that the check isn't run with half of it.
        Object? input;
        try {
          input = raw.isEmpty ? b['input'] ?? <String, dynamic>{} : jsonDecode('$raw');
        } on FormatException {
          input = null;
        }
        b['input'] = input is Map ? input : <String, dynamic>{};
        if (input is! Map) b['_broken'] = true;
      }
      content.add(b);
    }
    // When another model took over halfway, what the first one had begun can't be sent back.
    final switched = content.lastIndexWhere((b) => b['type'] == 'fallback');
    final kept = [
      for (final (i, b) in content.indexed)
        if (i >= switched || !const {'thinking', 'redacted_thinking', 'tool_use'}.contains(b['type'])) b,
    ];
    return {'content': kept, 'stop_reason': _stop, 'usage': _usage};
  }
}

/// Replaced by a pretend Claude in tests.
final claudeClientProvider = Provider<ClaudeClient Function(String key)>((_) => ClaudeClient.new);
