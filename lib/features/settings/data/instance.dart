import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';

/// Settings of the whole Coolify, not of one team.
class InstanceRepository {
  const InstanceRepository(this._api);
  final ApiClient _api;

  Future<Json> email() => _api.getObject('/settings/email');
  Future<void> updateEmail(Map<String, Object?> changes) => _api.patch('/settings/email', body: changes);

  Future<void> setMcp({required bool on}) => _api.post(on ? '/mcp/enable' : '/mcp/disable');
  Future<void> disableApi() => _api.post('/disable');

  Future<String> version() async => '${await _api.get('/version')}'.trim();

  /// Whether Coolify says it is well. It answers with an error while it upgrades its database.
  Future<bool> healthy() async {
    try {
      return '${await _api.get('/health')}'.trim() == 'OK';
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.server) return false;
      rethrow;
    }
  }
}

final instanceRepositoryProvider = Provider((ref) => InstanceRepository(ref.watch(apiProvider)));
final instanceEmailProvider = FutureProvider.autoDispose((ref) => ref.watch(instanceRepositoryProvider).email());
final instanceStateProvider = FutureProvider.autoDispose((ref) async {
  final repository = ref.watch(instanceRepositoryProvider);
  return (version: await repository.version(), healthy: await repository.healthy());
});

final appVersionProvider = FutureProvider((_) async {
  final info = await PackageInfo.fromPlatform();
  return info.buildNumber.isEmpty ? info.version : '${info.version} (${info.buildNumber})';
});
