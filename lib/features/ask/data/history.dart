import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/auth/session.dart';
import '../../../core/storage/secure_store.dart';
import '../ask_storage.dart';
import 'answer.dart';
import 'subject.dart';

@immutable
class PastQuestion {
  const PastQuestion({
    required this.at,
    required this.subject,
    required this.question,
    required this.answer,
    required this.cost,
    required this.model,
  });
  PastQuestion.fromJson(Json j)
    : this(
        at: j.date('at') ?? DateTime(2000),
        subject: AskSubject(
          SubjectKind.values.asNameMap()[j.str('kind')] ?? SubjectKind.application,
          j.str('uuid') ?? '',
          j.str('name') ?? '',
          appUuid: j.str('app'),
        ),
        question: j.str('question') ?? '',
        answer: AskAnswer.fromJson(j.object('answer') ?? const {}),
        cost: j.decimal('cost') ?? 0,
        model: j.str('model') ?? '',
      );
  final DateTime at;
  final AskSubject subject;
  final String question, model;
  final AskAnswer answer;
  final double cost;

  Json toJson() => {
    'at': at.toUtc().toIso8601String(),
    'kind': subject.kind.name,
    'uuid': subject.uuid,
    'name': subject.name,
    'app': ?subject.appUuid,
    'question': question,
    'answer': answer.toJson(),
    'cost': cost,
    'model': model,
  };
}

/// The last questions, newest first. In the secure storage, because answers quote logs.
final askHistoryProvider = AsyncNotifierProvider<AskHistory, List<PastQuestion>>(AskHistory.new);

class AskHistory extends AsyncNotifier<List<PastQuestion>> {
  static const most = 30;
  String? _id;

  @override
  Future<List<PastQuestion>> build() async {
    _id = ref.watch(sessionProvider.select((s) => s.value?.active?.id));
    if (_id == null) return const [];
    try {
      final raw = await ref.read(secureStoreProvider).read(AskStorage.history(_id!));
      return raw == null ? const [] : [for (final j in jsonList(jsonDecode(raw))) PastQuestion.fromJson(j)];
    } catch (_) {
      // Old answers are not worth an error.
      return const [];
    }
  }

  Future<void> _save(List<PastQuestion> all) async {
    if (_id == null) return;
    await ref.read(secureStoreProvider).write(AskStorage.history(_id!), jsonEncode([for (final q in all) q.toJson()]));
    state = AsyncData(all);
  }

  Future<void> add(PastQuestion q) async => _save([q, ...(await future).take(most - 1)]);
  Future<void> remove(PastQuestion q) async => _save([
    for (final o in await future)
      if (o.at != q.at) o,
  ]);
  Future<void> clear() async {
    if (_id == null) return;
    await ref.read(secureStoreProvider).delete(AskStorage.history(_id!));
    state = const AsyncData([]);
  }
}
