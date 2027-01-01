import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session.dart';
import 'api_client.dart';

/// The connection for the signed-in Coolify. Changing connection rebuilds everything that reads it.
final apiProvider = Provider<ApiClient>((ref) {
  final c = ref.watch(sessionProvider.select((s) => s.value?.active));
  if (c == null) throw const ApiException(ApiErrorKind.unauthenticated, 'Sign in first.');
  final api = ApiClient(baseUrl: c.baseUrl, token: c.token);
  ref.onDispose(api.close);
  return api;
});

/// Reloads the calling provider every [every] while someone is looking at it and the app is in front.
///
/// ```dart
/// final serversProvider = FutureProvider.autoDispose((ref) {
///   ref.refreshEvery(const Duration(seconds: 15));
///   return ref.watch(apiProvider).getList('/servers');
/// });
/// ```
extension RefreshEvery on Ref {
  void refreshEvery(Duration every) {
    final timer = Timer(every, () {
      final s = WidgetsBinding.instance.lifecycleState;
      if (s == null || s == AppLifecycleState.resumed) {
        invalidateSelf();
      } else {
        // Catch up when the app comes back.
        late final AppLifecycleListener l;
        l = AppLifecycleListener(onResume: () {
          l.dispose();
          invalidateSelf();
        });
        onDispose(l.dispose);
      }
    });
    onDispose(timer.cancel);
  }
}
