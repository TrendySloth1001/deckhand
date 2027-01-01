import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'phone_channel.dart';

/// Tells the time since some fixed moment. Null when it can't be told.
typedef SteadyClock = Future<Duration?> Function();

/// A clock for measuring how long something took. The phone's date can be set back by whoever holds it,
/// which would make a long absence look short. This one can't be set, and goes on while the phone sleeps.
final steadyClockProvider = Provider<SteadyClock>((_) => _now);

Future<Duration?> _now() async {
  // Only on a computer, for development and tests.
  if (!hasPhoneChannel) return Duration(milliseconds: DateTime.now().millisecondsSinceEpoch);
  try {
    final ms = await phoneChannel.invokeMethod<int>('uptime');
    return ms == null ? null : Duration(milliseconds: ms);
  } catch (_) {
    return null;
  }
}

/// A moment on a [SteadyClock].
class SteadyMoment {
  SteadyMoment(this._clock) {
    known = _clock().then((v) => _at = v);
  }
  final SteadyClock _clock;

  /// Done when the clock has answered.
  late final Future<void> known;
  Duration? _at;

  /// Whether at least [time] has passed. Also true when that isn't certain: the clock gave no answer, or went back.
  /// An answer that only comes when the phone wakes the app up again is as good as none.
  Future<bool> isOver(Duration time) async {
    final at = _at;
    if (at == null) return true;
    final now = await _clock();
    return now == null || now < at || now - at >= time;
  }
}
