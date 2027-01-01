import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import 'json.dart';

enum ApiErrorKind { offline, timeout, certificate, unauthenticated, forbidden, notFound, validation, rateLimited, server, other }

/// What went wrong, in words that can be shown. It never holds the token, a header or a request body.
class ApiException implements Exception {
  const ApiException(this.kind, this.message, {this.status, this.fieldErrors = const {}, this.conflicts = const []});

  final ApiErrorKind kind;
  final String message;
  final int? status;

  /// Field name to problem, from a 422 answer. Forms show these under the field.
  final Map<String, String> fieldErrors;

  /// What already uses a domain, from a 409 answer. Sending `force_domain_override: true` goes ahead anyway.
  final List<Json> conflicts;

  @override
  String toString() => message;
}

/// Talks to one Coolify. Paths are relative to /api/v1, for example `/servers`.
class ApiClient {
  ApiClient({required String baseUrl, required String token, HttpClientAdapter? adapter})
      : _dio = Dio(
          BaseOptions(
            baseUrl: '$baseUrl/api/v1',
            connectTimeout: const Duration(seconds: 15),
            sendTimeout: const Duration(seconds: 60),
            receiveTimeout: const Duration(seconds: 60),
            headers: {'Authorization': 'Bearer $token', 'Accept': 'application/json'},
            // A redirect could carry the token to another address.
            followRedirects: false,
            validateStatus: (s) => s != null && s >= 200 && s < 300,
          ),
        ) {
    _dio.httpClientAdapter = adapter ??
        IOHttpClientAdapter(createHttpClient: () => HttpClient()..idleTimeout = const Duration(seconds: 20));
  }

  final Dio _dio;

  Future<dynamic> get(String path, {Map<String, dynamic>? query, CancelToken? cancel}) => _send('GET', path, query: query, cancel: cancel);
  Future<dynamic> post(String path, {Object? body, Map<String, dynamic>? query, CancelToken? cancel, Duration? timeout, void Function(int, int)? onSend}) =>
      _send('POST', path, body: body, query: query, cancel: cancel, timeout: timeout, onSend: onSend);
  Future<dynamic> patch(String path, {Object? body, Map<String, dynamic>? query}) => _send('PATCH', path, body: body, query: query);
  Future<dynamic> put(String path, {Object? body}) => _send('PUT', path, body: body);
  Future<dynamic> delete(String path, {Object? body, Map<String, dynamic>? query}) => _send('DELETE', path, body: body, query: query);

  Future<Json> getObject(String path, {Map<String, dynamic>? query, CancelToken? cancel}) async {
    final r = await get(path, query: query, cancel: cancel);
    if (r is Map) return Map<String, dynamic>.from(r);
    throw const ApiException(ApiErrorKind.other, 'Coolify sent an answer this app does not understand.');
  }

  /// Accepts both a plain list and a paged `{data: [...]}`.
  Future<List<Json>> getList(String path, {Map<String, dynamic>? query, CancelToken? cancel}) async => jsonList(await get(path, query: query, cancel: cancel));

  void close() => _dio.close(force: true);

  Future<dynamic> _send(String method, String path,
      {Object? body, Map<String, dynamic>? query, CancelToken? cancel, Duration? timeout, void Function(int, int)? onSend}) async {
    try {
      final r = await _dio.request<dynamic>(
        path,
        data: body,
        queryParameters: query,
        cancelToken: cancel,
        onSendProgress: onSend,
        options: Options(method: method, sendTimeout: timeout, receiveTimeout: timeout),
      );
      return r.data;
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) rethrow;
      throw toApiException(e);
    }
  }
}

ApiException toApiException(DioException e) {
  final status = e.response?.statusCode;
  if (status == null) {
    final cause = e.error;
    if (e.type == DioExceptionType.badCertificate || cause is HandshakeException || cause is TlsException) {
      return const ApiException(ApiErrorKind.certificate, "This server's security certificate can't be trusted, so nothing was sent.");
    }
    return switch (e.type) {
      DioExceptionType.connectionTimeout || DioExceptionType.receiveTimeout || DioExceptionType.sendTimeout =>
        const ApiException(ApiErrorKind.timeout, 'The server took too long to answer.'),
      _ => const ApiException(ApiErrorKind.offline, "Can't reach the server. Check your connection."),
    };
  }
  final data = e.response?.data;
  final raw = data is Map ? data['message'] ?? data['error'] : null;
  final said = raw is String && raw.isNotEmpty && raw.length < 400 ? raw : null;
  final fields = <String, String>{};
  if (data is Map && data['errors'] is Map) {
    (data['errors'] as Map).forEach((k, v) => fields['$k'] = v is List ? v.join(' ') : '$v');
  } else if (data is Map && data['errors'] is List) {
    // Some routes only name the fields they don't accept.
    for (final f in data['errors'] as List) {
      fields['$f'] = 'Coolify does not accept this.';
    }
  }
  return switch (status) {
    >= 300 && < 400 => ApiException(ApiErrorKind.other, 'The server sent the app to a different address. Check the address you entered.', status: status),
    401 => ApiException(ApiErrorKind.unauthenticated, 'Coolify no longer accepts this token.', status: status),
    403 => ApiException(ApiErrorKind.forbidden, said ?? "Your token isn't allowed to do this.", status: status),
    404 => ApiException(ApiErrorKind.notFound, said ?? 'This no longer exists on the server.', status: status),
    400 || 409 || 422 => ApiException(ApiErrorKind.validation, said ?? 'Some details need fixing.', status: status, fieldErrors: fields, conflicts: data is! Map ? const [] : data['conflict'] is Map ? jsonList([data['conflict']]) : jsonList(data['conflicts'])),
    429 => ApiException(ApiErrorKind.rateLimited, 'Too many requests. Wait a moment and try again.', status: status),
    >= 500 => ApiException(ApiErrorKind.server, said ?? 'Coolify had a problem (error $status).', status: status),
    _ => ApiException(ApiErrorKind.other, said ?? 'Something went wrong (error $status).', status: status),
  };
}
