import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/providers.dart';

/// Errors that the next request would only get again.
bool _isFinal(Object error) =>
    error is ApiException &&
    const {ApiErrorKind.notFound, ApiErrorKind.forbidden, ApiErrorKind.unauthenticated}.contains(error.kind);

extension RefreshWhile on Ref {
  /// Loads something, and loads it again [every] few seconds for as long as it is [changing].
  /// A failed request doesn't end that: one lost answer must not freeze a page that is being watched.
  Future<T> refreshWhile<T>(
    Future<T> Function() load, {
    required bool Function(T) changing,
    Duration every = const Duration(seconds: 3),
  }) async {
    try {
      final value = await load();
      if (mounted && changing(value)) refreshEvery(every);
      return value;
    } catch (e) {
      if (mounted && !_isFinal(e)) refreshEvery(every * 2);
      rethrow;
    }
  }
}
