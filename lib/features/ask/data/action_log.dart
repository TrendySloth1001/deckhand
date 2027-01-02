import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/auth/session.dart';
import '../../../core/storage/secure_store.dart';
import '../ask_storage.dart';

@immutable
class LoggedAction {
  const LoggedAction(this.at, this.what, this.result, {this.ok = true});
  LoggedAction.fromJson(Json j)
    : this(j.date('at') ?? DateTime(2000), j.str('what') ?? '', j.str('result') ?? '', ok: j.boolean('ok') ?? false);
  final DateTime at;
  final String what, result;
  final bool ok;
  Json toJson() => {'at': at.toUtc().toIso8601String(), 'what': what, 'result': result, 'ok': ok};
}

/// Everything that Ask did after an approval, newest first. Only on this phone.
final actionLogProvider = AsyncNotifierProvider<ActionLog, List<LoggedAction>>(ActionLog.new);

class ActionLog extends AsyncNotifier<List<LoggedAction>> {
  static const most = 100;
  String? _id;

  @override
  Future<List<LoggedAction>> build() async {
    _id = ref.watch(sessionProvider.select((s) => s.value?.active?.id));
    if (_id == null) return const [];
    try {
      final raw = await ref.read(secureStoreProvider).read(AskStorage.log(_id!));
      return raw == null ? const [] : [for (final j in jsonList(jsonDecode(raw))) LoggedAction.fromJson(j)];
    } catch (_) {
      return const [];
    }
  }

  Future<void> add(LoggedAction a) async {
    final all = [a, ...(await future).take(most - 1)];
    if (_id == null) return;
    state = AsyncData(all);
    await ref.read(secureStoreProvider).write(AskStorage.log(_id!), jsonEncode([for (final x in all) x.toJson()]));
  }
}
