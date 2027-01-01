import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../resource_ref.dart';
import 'integration_tokens.dart';

/// Where a resource's `{{vault.NAME}}` variables come from.
class SecretSource {
  SecretSource(Json j)
    : linked = j.boolean('linked') ?? false,
      tokenUuid = j.str('integration_token_uuid'),
      provider = TokenProvider.of(j.str('provider')),
      settings = j.object('settings') ?? const {},
      tokens = [for (final t in j.objects('available_tokens')) SecretToken(t)];

  final bool linked;
  final String? tokenUuid;
  final TokenProvider? provider;
  final Json settings;
  final List<SecretToken> tokens;

  SecretToken? get token => tokens.where((t) => t.uuid == tokenUuid).firstOrNull;
}

class SecretToken {
  SecretToken(Json j)
    : uuid = j.str('uuid') ?? '',
      name = j.str('name') ?? 'Token',
      provider = TokenProvider.of(j.str('provider'));
  final String uuid, name;
  final TokenProvider? provider;
}

final secretSourceProvider = FutureProvider.autoDispose.family<SecretSource, ResourceRef>(
  (ref, r) async => SecretSource(await ref.watch(apiProvider).getObject('${r.api}/secret-manager')),
);

final secretKeysProvider = FutureProvider.autoDispose.family<List<String>, ResourceRef>((ref, r) async {
  final j = await ref.watch(apiProvider).getObject('${r.api}/secret-manager/keys');
  return [for (final k in j['keys'] is List ? j['keys'] as List : const []) '$k'];
});

final secretManagerProvider = Provider<SecretManagerRepository>(
  (ref) => SecretManagerRepository(ref.watch(apiProvider)),
);

class SecretManagerRepository {
  const SecretManagerRepository(this._api);
  final ApiClient _api;

  Future<void> link(ResourceRef r, String tokenUuid, Json settings) =>
      _api.patch('${r.api}/secret-manager', body: {'integration_token_uuid': tokenUuid, 'settings': settings});
  Future<void> unlink(ResourceRef r) => _api.delete('${r.api}/secret-manager');
  Future<void> addKey(ResourceRef r, String key) => _api.post('${r.api}/secret-manager/references', body: {'key': key});

  /// Returns how many variables were added.
  Future<int> importAll(ResourceRef r) async {
    final j = await _api.post('${r.api}/secret-manager/import');
    return j is Map && j['imported'] is List ? (j['imported'] as List).length : 0;
  }
}
