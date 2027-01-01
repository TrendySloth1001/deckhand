import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../../ui/status.dart';

/// How a restore is going.
class RestoreStatus {
  const RestoreStatus(this.json);
  final Json json;

  static const _ended = {'finished', 'error', 'killed', 'cancelled', 'closed'};

  bool get ended => _ended.contains(json.str('status'));

  /// Null for a token without `read:sensitive`.
  String? get output => json.str('output');

  ResourceStatus get status => switch (json.str('status')) {
    'queued' => const ResourceStatus('Queued', Tone.neutral, changing: true),
    'in_progress' => const ResourceStatus('Restoring', Tone.accent, changing: true),
    'finished' when (json.integer('exit_code') ?? 0) == 0 => const ResourceStatus('Restored', Tone.success),
    'cancelled' => const ResourceStatus('Cancelled', Tone.neutral),
    _ => const ResourceStatus('Failed', Tone.error),
  };
}

/// Puts a backup back into a database.
class RestoreRepository {
  const RestoreRepository(this._api);
  final ApiClient _api;

  static const maxBytes = 10 * 1024 * 1024 * 1024;

  /// The website sends parts of 10 MB. A smaller part loses less on a weak mobile connection.
  static const partBytes = 5 * 1024 * 1024;

  Future<int> start(String database, Map<String, Object?> values) async {
    final r = await _api.post('/databases/$database/imports', body: values);
    final id = r is Map ? Json.from(r).integer('id') : null;
    if (id == null) throw const FormatException('Coolify did not say whether the restore started.');
    return id;
  }

  Future<RestoreStatus> status(String database, int id) async =>
      RestoreStatus(await _api.getObject('/databases/$database/imports/$id'));

  /// Sends a file in parts and returns the upload id to restore from.
  Future<String> upload(
    String database, {
    required String name,
    required int size,
    required Stream<List<int>> bytes,
    required void Function(double done) onProgress,
    CancelToken? cancel,
  }) async {
    if (size <= 0) throw const FormatException('This file is empty.');
    if (size > maxBytes) throw const FormatException('The file is larger than 10 GB, the most Coolify takes.');
    final id = _uuid();
    final count = (size / partBytes).ceil();
    var index = 0, sent = 0;

    Future<void> send(Uint8List part) async {
      await _api.post(
        '/databases/$database/imports/uploads',
        body: FormData.fromMap({
          'upload_id': id,
          'dzchunkindex': index,
          'dztotalchunkcount': count,
          'dzchunksize': partBytes,
          'dzchunkbyteoffset': sent,
          'dztotalfilesize': size,
          'file': MultipartFile.fromBytes(part, filename: name),
        }),
        cancel: cancel,
        timeout: const Duration(minutes: 10),
      );
      index++;
      sent += part.length;
      onProgress(sent / size);
    }

    final waiting = BytesBuilder(copy: false);
    await for (final piece in bytes) {
      waiting.add(piece);
      if (waiting.length < partBytes) continue;
      final all = waiting.takeBytes();
      var at = 0;
      for (; all.length - at >= partBytes; at += partBytes) {
        await send(Uint8List.sublistView(all, at, at + partBytes));
      }
      if (at < all.length) waiting.add(Uint8List.sublistView(all, at));
    }
    if (waiting.isNotEmpty) await send(waiting.takeBytes());
    if (sent != size) throw const FormatException('The file changed while it was being sent. Try again.');
    return id;
  }
}

String _uuid() {
  final r = Random.secure();
  final b = [for (var i = 0; i < 16; i++) r.nextInt(256)];
  b[6] = b[6] & 0x0f | 0x40;
  b[8] = b[8] & 0x3f | 0x80;
  final h = [for (final v in b) v.toRadixString(16).padLeft(2, '0')].join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

final restoreRepositoryProvider = Provider((ref) => RestoreRepository(ref.watch(apiProvider)));

final restoreStatusProvider = FutureProvider.autoDispose.family<RestoreStatus, (String, int)>((ref, key) async {
  final status = await ref.watch(restoreRepositoryProvider).status(key.$1, key.$2);
  if (!status.ended && ref.mounted) ref.refreshEvery(const Duration(seconds: 2));
  return status;
});

/// The last restore started from this phone for each database. Coolify has no list of them.
final lastRestoreProvider = NotifierProvider<LastRestore, Map<String, int>>(LastRestore.new);

class LastRestore extends Notifier<Map<String, int>> {
  @override
  Map<String, int> build() {
    ref.watch(apiProvider);
    return const {};
  }

  void started(String database, int id) => state = {...state, database: id};
}
