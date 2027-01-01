import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/app_lock.dart';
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

/// Reloads the calling provider [every] so often while someone is looking at it, and the app is in front and unlocked.
///
/// The time starts when the answer or the error has come, wherever in the provider this is called.
/// So a slow server is never asked again while it is still answering, and its answer is always shown.
///
/// ```dart
/// final serversProvider = FutureProvider.autoDispose((ref) {
///   ref.refreshEvery(const Duration(seconds: 15));
///   return ref.watch(apiProvider).getList('/servers');
/// });
/// ```
extension RefreshEvery on Ref {
  void refreshEvery(Duration every) {
    Timer? timer;
    onDispose(() => timer?.cancel());
    var waiting = true;
    void start() {
      if (!waiting) return;
      waiting = false;
      timer = Timer(every, _reloadWhenSeen);
    }

    _onAnswer(start);
  }

  /// Runs [then] when this provider has something to show: a value, or an error.
  void _onAnswer(void Function() then) {
    void look(Object? _, Object? now) {
      if (now is! AsyncValue || !now.isLoading) then();
    }

    // Every ref has this, but the package only shows it on notifiers.
    (this as dynamic).listenSelf(look, onError: (Object _, StackTrace _) => then());
  }

  void _reloadWhenSeen() {
    if (!mounted) return;
    final s = WidgetsBinding.instance.lifecycleState;
    if (s != null && s != AppLifecycleState.resumed) {
      // Catch up when the app comes back, once it is clear whether that locks it.
      var back = false;
      final l = AppLifecycleListener(onResume: () async {
        if (back) return;
        back = true;
        if (mounted && exists(appLockProvider)) await read(appLockProvider.notifier).settled;
        _reloadWhenSeen();
      });
      onDispose(l.dispose);
    } else if (exists(appLockProvider) && read(appLockProvider) == AppLockState.locked) {
      // The pages behind the lock are still there, but nobody sees them.
      late final ProviderSubscription<AppLockState> lock;
      lock = container.listen(appLockProvider, (_, now) {
        if (now == AppLockState.locked) return;
        lock.close();
        _reloadWhenSeen();
      });
      onDispose(lock.close);
    } else {
      invalidateSelf();
    }
  }
}
