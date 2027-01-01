import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';

enum TokenProvider {
  cloudflare('Cloudflare'),
  doppler('Doppler'),
  infisical('Infisical'),
  vault('HashiCorp Vault');

  const TokenProvider(this.label);
  final String label;

  static TokenProvider? of(String? name) => values.asNameMap()[name];
}

class IntegrationToken {
  IntegrationToken(Json j)
    : uuid = j.str('uuid') ?? '',
      name = j.str('name') ?? 'Token',
      provider = TokenProvider.of(j.str('provider')),
      providerName = TokenProvider.of(j.str('provider'))?.label ?? j.str('provider') ?? 'Unknown',
      capabilities = [for (final c in j['capabilities'] is List ? j['capabilities'] as List : const []) '$c'],
      automaticDns = j.boolean('automatic_dns'),
      proxiedDns = j.boolean('proxied_dns'),
      zones = j.integer('dns_zones_count'),
      syncedAt = j.date('zones_synced_at'),
      createdAt = j.date('created_at');

  final String uuid, name, providerName;
  final TokenProvider? provider;
  final List<String> capabilities;
  final bool? automaticDns, proxiedDns;
  final int? zones;
  final DateTime? syncedAt, createdAt;

  bool get isCloudflare => provider == TokenProvider.cloudflare;
  bool get givesSecrets => capabilities.contains('secrets');
  String get capabilityText => [
    for (final c in capabilities)
      switch (c) {
        'dns' => 'DNS',
        'tunnel' => 'Cloudflare Tunnel',
        'secrets' => 'Secrets',
        _ => c,
      },
  ].join(', ');
}

const _path = '/security/integration-tokens';

final integrationTokensProvider = FutureProvider.autoDispose<List<IntegrationToken>>(
  (ref) async => [for (final j in await ref.watch(apiProvider).getList(_path)) IntegrationToken(j)],
);

final integrationTokenProvider = FutureProvider.autoDispose.family<IntegrationToken, String>(
  (ref, uuid) async => IntegrationToken(await ref.watch(apiProvider).getObject('$_path/$uuid')),
);

final integrationTokenRepositoryProvider = Provider<IntegrationTokenRepository>(
  (ref) => IntegrationTokenRepository(ref.watch(apiProvider)),
);

class IntegrationTokenRepository {
  const IntegrationTokenRepository(this._api);
  final ApiClient _api;

  Future<void> create(Json body) => _api.post(_path, body: body);
  Future<void> update(String uuid, Json body) => _api.patch('$_path/$uuid', body: body);
  Future<void> delete(String uuid) => _api.delete('$_path/$uuid');
  Future<int> syncZones(String uuid) async {
    final j = await _api.post('$_path/$uuid/sync-zones');
    return j is Map<String, dynamic> ? j.integer('zones_count') ?? 0 : 0;
  }
}
