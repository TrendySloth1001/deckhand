import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

/// Asks for a fingerprint, face or the phone's own PIN.
abstract interface class DeviceAuth {
  Future<bool> available();
  Future<bool> confirm(String reason);
}

class PhoneAuth implements DeviceAuth {
  final _auth = LocalAuthentication();

  @override
  Future<bool> available() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> confirm(String reason) async {
    try {
      return await _auth.authenticate(localizedReason: reason);
    } catch (_) {
      return false;
    }
  }
}

/// Lets a debug build run where no screen lock can be set, such as an automated test. Ignored in release builds.
class NoAuth implements DeviceAuth {
  @override
  Future<bool> available() async => true;
  @override
  Future<bool> confirm(String reason) async => true;
}

final deviceAuthProvider = Provider<DeviceAuth>((_) {
  if (kDebugMode && const bool.fromEnvironment('DECKHAND_NO_LOCK')) return NoAuth();
  return PhoneAuth();
});

enum AppLockState { locked, unlocked }

final appLockProvider = NotifierProvider<AppLock, AppLockState>(AppLock.new);

/// The app can control live servers, so it opens locked and locks again after a minute away.
class AppLock extends Notifier<AppLockState> {
  static const grace = Duration(minutes: 1);
  DateTime? _leftAt;

  /// True while the phone's own dialog is up: that also counts as leaving the app.
  bool _asking = false;
  DateTime? _confirmedAt;

  @override
  AppLockState build() {
    final l = AppLifecycleListener(
      onHide: () => _leftAt ??= DateTime.now(),
      onShow: () {
        final left = _leftAt;
        _leftAt = null;
        if (!_asking && left != null && DateTime.now().difference(left) >= grace) lock();
      },
    );
    ref.onDispose(l.dispose);
    return AppLockState.locked;
  }

  void lock() {
    _confirmedAt = null;
    state = AppLockState.locked;
  }

  Future<bool> unlock() async {
    if (_asking) return false;
    final ok = await _ask('Unlock Deckhand');
    if (ok) state = AppLockState.unlocked;
    return ok;
  }

  /// For things that can't be undone or that show a secret. Asks again unless just confirmed.
  Future<bool> confirm(String reason) async {
    final at = _confirmedAt;
    if (at != null && DateTime.now().difference(at) < const Duration(minutes: 2)) return true;
    return _ask(reason);
  }

  Future<bool> _ask(String reason) async {
    _asking = true;
    try {
      final ok = await ref.read(deviceAuthProvider).confirm(reason);
      if (ok) _confirmedAt = DateTime.now();
      return ok;
    } finally {
      _asking = false;
    }
  }
}
