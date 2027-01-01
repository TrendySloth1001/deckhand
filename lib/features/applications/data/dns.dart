import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';

class DnsHost {
  DnsHost(Json j)
    : hostname = j.str('hostname') ?? '',
      providers = [for (final p in j.objects('providers')) DnsProvider(p)],
      records = [for (final r in j.objects('records')) DnsRecord(r)];
  final String hostname;
  final List<DnsProvider> providers;
  final List<DnsRecord> records;
}

class DnsProvider {
  DnsProvider(Json j)
    : tokenUuid = j.str('integration_token_uuid') ?? '',
      name = j.str('integration_token_name') ?? 'DNS provider',
      zone = j.str('zone') ?? '';
  final String tokenUuid, name, zone;
}

class DnsRecord {
  DnsRecord(Json j)
    : type = j.str('type') ?? 'A',
      address = j.str('address') ?? '',
      owned = j.boolean('owned') ?? false;
  final String type, address;

  /// Made by Coolify, so Coolify may also delete it.
  final bool owned;
}

class AppDns {
  AppDns(Json j)
    : address = j.str('default_address'),
      addresses = [for (final a in j['public_addresses'] is List ? j['public_addresses'] as List : const []) '$a'],
      hosts = [for (final h in j.objects('hostnames')) DnsHost(h)];
  final String? address;
  final List<String> addresses;
  final List<DnsHost> hosts;
}

final appDnsProvider = FutureProvider.autoDispose.family<AppDns, String>(
  (ref, uuid) async => AppDns(await ref.watch(apiProvider).getObject('/applications/$uuid/dns')),
);

final dnsWriterProvider = Provider<DnsWriter>((ref) => DnsWriter(ref.watch(apiProvider)));

class DnsWriter {
  const DnsWriter(this._api);
  final ApiClient _api;

  /// A record that points elsewhere fails with [ApiException.conflicts]: its `record_id` and `current` go to [replace].
  Future<void> create(String uuid, Json body) => _api.post('/applications/$uuid/dns', body: body);
  Future<void> replace(String uuid, Json body) => _api.post('/applications/$uuid/dns/replace', body: body);

  /// Returns what Coolify did with the record, in its own words.
  Future<String> release(String uuid, String host, {required bool deleteRecord}) async {
    final r = await _api.delete(
      '/applications/$uuid/dns/${Uri.encodeComponent(host)}',
      query: {'delete_record': '$deleteRecord'},
    );
    return r is Map && r['message'] is String ? r['message'] as String : 'Done';
  }
}
