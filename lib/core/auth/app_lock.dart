import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import '../device/steady_clock.dart';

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

  /// How long a confirmation is good for, as long as the app stays in front.
  static const confirmedFor = Duration(minutes: 2);
  SteadyMoment? _left, _confirmed;
  bool _hidden = false;

  /// True while the phone's own dialog is up.
  bool _asking = false;
  Future<void> _settled = Future.value();

  /// Done once it is clear whether the app locks after coming back. Until then nothing may be shown.
  Future<void> get settled => _settled;

  @override
  AppLockState build() {
    final l = AppLifecycleListener(
      onHide: () {
        _hidden = true;
        _confirmed = null;
        _left ??= _now();
      },
      onShow: () {
        _hidden = false;
        _settled = _lockAfterAbsence();
      },
    );
    ref.onDispose(l.dispose);
    return AppLockState.locked;
  }

  SteadyMoment _now() => SteadyMoment(ref.read(steadyClockProvider));

  Future<void> _lockAfterAbsence() async {
    final left = _left;
    if (left == null) return;
    final over = await left.isOver(grace);
    // Another moment, or none, means that someone proved who they are in between.
    if (!ref.mounted || !identical(left, _left)) return;
    if (!_hidden) _left = null;
    if (over) lock();
  }

  void lock() {
    _confirmed = null;
    state = AppLockState.locked;
  }

  Future<bool> unlock() async {
    if (_asking) return false;
    final ok = await _ask('Unlock Deckhand');
    if (ok) state = AppLockState.unlocked;
    return ok;
  }

  /// For things that can't be undone or that show a secret. Asks again unless just confirmed.
  /// Unlocking doesn't count, so someone who takes an open phone still has to prove who they are.
  Future<bool> confirm(String reason) async {
    final last = _confirmed;
    if (last != null && !await last.isOver(confirmedFor) && identical(last, _confirmed)) return true;
    if (_asking) return false;
    final ok = await _ask(reason);
    if (ok && ref.mounted) await (_confirmed = _now()).known;
    return ok;
  }

  /// Asks every time, also right after another confirmation.
  Future<bool> confirmNow(String reason) {
    _confirmed = null;
    return confirm(reason);
  }

  Future<bool> _ask(String reason) async {
    _asking = true;
    final wasOpen = state == AppLockState.unlocked;
    try {
      final ok = await ref.read(deviceAuthProvider).confirm(reason);
      if (ok && ref.mounted) {
        // Some phones ask on a screen of their own, which hides the app. Whoever answered was here just now.
        _left = _hidden ? _now() : null;
        if (wasOpen) state = AppLockState.unlocked;
      }
      return ok;
    } finally {
      _asking = false;
    }
  }
}
