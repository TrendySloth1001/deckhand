import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../../ui/ui.dart';
import 'service.dart';

/// A file from the phone, read in pieces so that a large backup doesn't fill the memory.
class BackupFile {
  const BackupFile({required this.name, required this.size, required this.read});
  final String name;
  final int size;
  final Stream<List<int>> Function() read;
}

/// A restore that Coolify is running, or has run.
class RestoreRun {
  RestoreRun(this.json);
  final Json json;

  String get state => json.str('status') ?? 'queued';
  bool get isOver => const {'finished', 'error', 'killed', 'cancelled', 'closed'}.contains(state);

  /// Hidden from a token that can't read secrets.
  String? get output => json.str('output');
  DateTime? get startedAt => json.date('created_at');

  ResourceStatus get status => switch (state) {
    'queued' => const ResourceStatus('Queued', Tone.neutral, changing: true),
    'in_progress' => const ResourceStatus('Restoring', Tone.accent, changing: true),
    'finished' => const ResourceStatus('Restored', Tone.success),
    'cancelled' => const ResourceStatus('Cancelled', Tone.neutral),
    'error' || 'killed' || 'closed' => const ResourceStatus('Failed', Tone.error),
    _ => ResourceStatus(state, Tone.neutral),
  };
}

@immutable
class RestoreState {
  const RestoreState({this.uploading, this.runId, this.error});

  /// From 0 to 1 while the file is on its way.
  final double? uploading;
  final int? runId;
  final Object? error;
}

/// Sends a backup into a database of a service. It lives outside the screen, so leaving the page doesn't stop an upload.
class RestoreJob extends Notifier<RestoreState> {
  RestoreJob(this.key);
  final PartKey key;

  /// The website sends pieces of this size too, which fits PHP's usual upload limit.
  static const chunkSize = 10000000;

  @override
  RestoreState build() {
    ref.watch(apiProvider);
    return const RestoreState();
  }

  Future<void> start(Map<String, Object?> options, {BackupFile? file}) async {
    final api = ref.read(apiProvider);
    try {
      final body = {...options};
      if (file != null) {
        state = const RestoreState(uploading: 0);
        body['upload_id'] = await _upload(api, file);
      }
      final answer = await api.post('${key.api}/imports', body: body);
      if (!ref.mounted) return;
      state = RestoreState(runId: answer is Map ? Map<String, dynamic>.from(answer).integer('id') : null);
    } catch (e) {
      if (ref.mounted) state = RestoreState(error: e);
    }
  }

  Future<String> _upload(ApiClient api, BackupFile file) async {
    if (file.size == 0) throw const ApiException(ApiErrorKind.other, 'This file is empty.');
    final id = _uuid();
    final total = (file.size / chunkSize).ceil();
    var index = 0, sent = 0;
    Future<void> send(Uint8List bytes) async {
      final form = FormData.fromMap({
        'upload_id': id,
        'dzchunkindex': '$index',
        'dztotalchunkcount': '$total',
        'dzchunksize': '$chunkSize',
        'dzchunkbyteoffset': '$sent',
        'dztotalfilesize': '${file.size}',
        'file': MultipartFile.fromBytes(bytes, filename: file.name),
      });
      final before = sent;
      await api.post(
        '${key.api}/imports/uploads',
        body: form,
        timeout: const Duration(minutes: 10),
        onSend: (done, all) {
          if (ref.mounted && file.size > 0) {
            state = RestoreState(uploading: ((before + min(done, bytes.length)) / file.size).clamp(0, 1));
          }
        },
      );
      index++;
      sent += bytes.length;
    }

    var buffer = BytesBuilder(copy: false);
    await for (final piece in file.read()) {
      buffer.add(piece);
      while (buffer.length >= chunkSize) {
        final all = buffer.takeBytes();
        await send(Uint8List.sublistView(all, 0, chunkSize));
        buffer = BytesBuilder(copy: false)..add(Uint8List.sublistView(all, chunkSize));
      }
    }
    if (buffer.isNotEmpty) await send(buffer.takeBytes());
    if (sent != file.size) throw const ApiException(ApiErrorKind.other, "The whole file couldn't be read. Try again.");
    return id;
  }

  static String _uuid() {
    final r = Random.secure();
    final b = [for (var i = 0; i < 16; i++) r.nextInt(256)];
    b[6] = b[6] & 0x0f | 0x40;
    b[8] = b[8] & 0x3f | 0x80;
    final h = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }
}

final restoreProvider = NotifierProvider.family<RestoreJob, RestoreState, PartKey>(RestoreJob.new);

final restoreRunProvider = FutureProvider.autoDispose.family<RestoreRun, (PartKey, int)>((ref, id) async {
  final api = ref.watch(apiProvider);
  final run = RestoreRun(await api.getObject('${id.$1.api}/imports/${id.$2}'));
  if (ref.mounted && !run.isOver) ref.refreshEvery(const Duration(seconds: 3));
  return run;
});

final backupStoragesProvider = FutureProvider.autoDispose(
  (ref) async => [
    for (final s in await ref.watch(apiProvider).getList('/s3-storages'))
      if (s.boolean('is_usable') ?? true) Option<Object>(s.str('uuid') ?? '', s.str('name') ?? 'Storage'),
  ],
);
