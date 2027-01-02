import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/auth/app_lock.dart';
import '../../../core/auth/session.dart';
import '../../../core/storage/prefs.dart';
import '../../../core/storage/secure_store.dart';
import '../ask_storage.dart';
import 'claude.dart';

/// The Claude API key of this phone. It never goes to Coolify, a server or a log.
final askKeyProvider = AsyncNotifierProvider<AskKey, String?>(AskKey.new);

class AskKey extends AsyncNotifier<String?> {
  @override
  Future<String?> build() {
    // Signing out of everything takes the key along.
    ref.watch(sessionProvider.select((s) => s.value?.connections.isEmpty));
    return ref.read(secureStoreProvider).read(AskStorage.key);
  }

  /// Kept only after Claude accepted it.
  Future<void> save(String key) async {
    final k = key.trim();
    if (!RegExp(r'^sk-ant-[A-Za-z0-9_-]{20,}$').hasMatch(k)) {
      throw const ClaudeException(ClaudeErrorKind.key, 'A Claude API key starts with sk-ant-. Copy it again.');
    }
    if (k.startsWith('sk-ant-admin')) {
      throw const ClaudeException(
        ClaudeErrorKind.key,
        'This is an admin key, which can change your Claude account. Make a normal API key instead.',
      );
    }
    final client = ref.read(claudeClientProvider)(k);
    try {
      await client.check(ref.read(askSettingsProvider).model.id);
    } finally {
      client.close();
    }
    await ref.read(secureStoreProvider).write(AskStorage.key, k);
    state = AsyncData(k);
  }

  Future<void> remove() async {
    await ref.read(secureStoreProvider).delete(AskStorage.key);
    state = const AsyncData(null);
  }
}

@immutable
class AskSettings {
  const AskSettings({required this.model, required this.daily});
  final ClaudeModel model;

  /// Questions a day.
  final int daily;
}

final askSettingsProvider = NotifierProvider<AskSettingsController, AskSettings>(AskSettingsController.new);

class AskSettingsController extends Notifier<AskSettings> {
  static const _model = 'ask.model', _daily = 'ask.daily', most = 200;

  @override
  AskSettings build() {
    final p = ref.watch(prefsProvider);
    return AskSettings(model: claudeModel(p.getString(_model)), daily: (p.getInt(_daily) ?? 20).clamp(1, most));
  }

  Future<void> save({String? model, int? daily}) async {
    final p = ref.read(prefsProvider);
    if (model != null) await p.setString(_model, model);
    if (daily != null) await p.setInt(_daily, daily);
    ref.invalidateSelf();
  }
}

/// What is never read, by uuid, for the Coolify in use. Null until the person has chosen, and then it can be empty.
final leftOutProvider = NotifierProvider<LeftOut, Set<String>?>(LeftOut.new);

class LeftOut extends Notifier<Set<String>?> {
  String? _id;

  @override
  Set<String>? build() {
    _id = ref.watch(sessionProvider.select((s) => s.value?.active?.id));
    return _id == null ? null : ref.watch(prefsProvider).getStringList(AskStorage.leftOut(_id!))?.toSet();
  }

  Future<void> save(Set<String> uuids) async {
    if (_id == null) return;
    await ref.read(prefsProvider).setStringList(AskStorage.leftOut(_id!), uuids.toList());
    state = uuids;
  }
}

/// Names that have to do with money are suggested to be left out.
bool looksLikePayments(String name) => RegExp(
  r'(^|[^a-z])(pg|pay\w*|payment\w*|gateway|billing|bank\w*|stripe|razorpay|wallet|payout\w*)([^a-z]|$)',
  caseSensitive: false,
).hasMatch(name);

/// How much was asked. Estimates, counted on this phone.
@immutable
class AskUsage {
  const AskUsage({this.today = 0, this.month = 0, this.cost = 0});
  final int today, month;
  final double cost;
}

final askUsageProvider = NotifierProvider<AskUsageController, AskUsage>(AskUsageController.new);

class AskUsageController extends Notifier<AskUsage> {
  static const _key = 'ask.usage';
  static String _day(DateTime d) => d.toIso8601String().substring(0, 10);

  @override
  AskUsage build() => _read(DateTime.now());

  AskUsage _read(DateTime now) {
    Json j;
    try {
      j = jsonDecode(ref.read(prefsProvider).getString(_key) ?? '{}') as Json;
    } catch (_) {
      j = {};
    }
    final day = j.str('day') ?? '';
    return AskUsage(
      today: day == _day(now) ? j.integer('today') ?? 0 : 0,
      month: day.startsWith(_day(now).substring(0, 7)) ? j.integer('month') ?? 0 : 0,
      cost: day.startsWith(_day(now).substring(0, 7)) ? j.decimal('cost') ?? 0 : 0,
    );
  }

  /// Read again each time, because a day can end while the app is open.
  int get leftToday => ref.read(askSettingsProvider).daily - _read(DateTime.now()).today;

  Future<void> add({int questions = 0, double cost = 0}) async {
    final now = DateTime.now(), u = _read(now);
    final next = AskUsage(today: u.today + questions, month: u.month + questions, cost: u.cost + cost);
    await ref
        .read(prefsProvider)
        .setString(_key, jsonEncode({'day': _day(now), 'today': next.today, 'month': next.month, 'cost': next.cost}));
    state = next;
  }
}

String dollars(double d) => d > 0 && d < 0.01 ? 'under \$0.01' : '\$${d.toStringAsFixed(2)}';

/// What Ask may do besides reading. All of it is off until the person turns it on.
enum AskPower {
  apps('Start, stop and deploy', 'Deploy, restart, start or stop an app, database or service.'),
  settings('Change limits and health checks', 'Set the memory or processor limit, or the health check of an app.'),
  look(
    'Commands that look',
    'Run a command from a fixed list on a server, such as docker logs. None of them changes anything.',
  ),
  lookAlone(
    "Don't ask before looking",
    'Commands that only look run by themselves. Everything that changes something still waits for you.',
  ),
  repair(
    'Commands that repair',
    'Restart a container, or clear unused image layers and old build files. Never your data.',
  );

  const AskPower(this.title, this.about);
  final String title, about;
}

final askPowersProvider = NotifierProvider<AskPowers, Set<AskPower>>(AskPowers.new);

class AskPowers extends Notifier<Set<AskPower>> {
  String? _id;

  @override
  Set<AskPower> build() {
    _id = ref.watch(sessionProvider.select((s) => s.value?.active?.id));
    if (_id == null) return const {};
    final saved = ref.watch(prefsProvider).getStringList(AskStorage.powers(_id!)) ?? const [];
    return {for (final n in saved) ?AskPower.values.asNameMap()[n]};
  }

  /// Turning something on needs the fingerprint. Turning it off never does.
  Future<bool> set(AskPower p, bool on) async {
    if (on && !await ref.read(appLockProvider.notifier).confirmNow('Let Ask: ${p.title}')) return false;
    final next = {...state};
    on ? next.add(p) : next.remove(p);
    if (on && p == AskPower.lookAlone) next.add(AskPower.look);
    if (!on && p == AskPower.look) next.remove(AskPower.lookAlone);
    await _save(next);
    return true;
  }

  Future<void> allOff() => _save(const {});

  Future<void> _save(Set<AskPower> next) async {
    if (_id == null) return;
    await ref.read(prefsProvider).setStringList(AskStorage.powers(_id!), [for (final p in next) p.name]);
    state = next;
  }
}
