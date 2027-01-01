import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../resource_ref.dart';

/// Which container's logs, and how many lines of them.
@immutable
class LogSource {
  const LogSource(this.resource, {this.subPath, this.containerName, this.composeService, this.lines = 200});
  final ResourceRef resource;
  final String? subPath;
  final String? containerName;

  /// One service of an application that is built from a Compose file.
  final String? composeService;
  final int lines;

  String get path => subPath == null ? '${resource.api}/logs' : '${resource.api}/$subPath/logs';

  Map<String, Object> get query => {
    'lines': lines,
    'show_timestamps': 'true',
    'service_name': ?composeService,
    // A whole service has no logs of its own: Coolify asks for the part, without the uuid after it.
    if (resource.kind == ResourceKind.service && subPath == null && containerName != null)
      'sub_service_name': containerName!.replaceFirst('-${resource.uuid}', ''),
  };

  @override
  bool operator ==(Object other) =>
      other is LogSource &&
      other.path == path &&
      other.containerName == containerName &&
      other.composeService == composeService &&
      other.lines == lines;
  @override
  int get hashCode => Object.hash(path, containerName, composeService, lines);
}

/// The last lines of the log, read again every few seconds. A container that is down is
/// asked for less often, so the log continues by itself when it is back.
final runtimeLogsProvider = FutureProvider.autoDispose.family<List<String>, LogSource>((ref, source) async {
  final api = ref.watch(apiProvider);
  void again(int seconds) {
    if (ref.mounted) ref.refreshEvery(Duration(seconds: seconds));
  }

  try {
    final j = await api.getObject(source.path, query: source.query);
    again(3);
    final text = j.str('logs') ?? '';
    return [
      for (final l in text.split('\n'))
        if (l.isNotEmpty) l,
    ];
  } on ApiException catch (e) {
    // A token's permissions don't change while someone waits.
    if (e.kind != ApiErrorKind.forbidden && e.kind != ApiErrorKind.unauthenticated) again(6);
    rethrow;
  }
});

/// The names under `services:` of an application built from a Compose file, and nothing for others.
final composeServicesProvider = FutureProvider.autoDispose.family<List<String>, String>((ref, uuid) async {
  final j = await ref.watch(apiProvider).getObject('/applications/$uuid');
  if (j.str('build_pack') != 'dockercompose') return const [];
  return _serviceNames(j.str('docker_compose_raw') ?? j.str('docker_compose') ?? '');
});

List<String> _serviceNames(String yaml) {
  final block = RegExp(r'^services:[^\n]*\n((?:[ \t#][^\n]*\n?|\n)*)', multiLine: true).firstMatch(yaml)?[1] ?? '';
  final indent = RegExp(r'^([ \t]+)[^\s#]', multiLine: true).firstMatch(block)?[1];
  if (indent == null) return const [];
  return [for (final m in RegExp('^$indent["\']?([\\w.-]+)["\']?\\s*:', multiLine: true).allMatches(block)) m[1]!];
}

/// Puts a newer tail of a log behind what is already shown, so lines never move while someone reads them.
/// Returns [shown] itself when nothing is new.
List<String> appendTail(List<String> shown, List<String> tail) {
  if (shown.isEmpty || tail.isEmpty) return tail.isEmpty ? shown : tail;
  for (var i = tail.length - 1; i >= 0; i--) {
    if (tail[i] != shown.last) continue;
    // A repeated line is only the same one if the lines before it match too.
    var same = true;
    for (var back = 1; back <= 5 && same && i - back >= 0 && shown.length - 1 - back >= 0; back++) {
      same = tail[i - back] == shown[shown.length - 1 - back];
    }
    if (same) return i == tail.length - 1 ? shown : [...shown, ...tail.skip(i + 1)];
  }
  return tail;
}
