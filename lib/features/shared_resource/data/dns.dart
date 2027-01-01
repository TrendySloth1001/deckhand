import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../../core/auth/session.dart';

class DnsZone {
  DnsZone(Json j)
    : zone = j.str('zone') ?? '',
      account = j.str('account_name'),
      tokenUuid = j.str('integration_token_uuid') ?? '',
      tokenName = j.str('integration_token_name') ?? 'Token',
      records = j.integer('managed_records_count') ?? 0;
  final String zone, tokenUuid, tokenName;
  final String? account;
  final int records;
}

class DnsHost {
  DnsHost(Json j)
    : hostname = j.str('hostname') ?? '',
      providers = [
        for (final p in j.objects('providers'))
          (
            tokenUuid: p.str('integration_token_uuid') ?? '',
            name: p.str('integration_token_name') ?? 'Token',
            zone: p.str('zone') ?? '',
          ),
      ],
      records = [
        for (final r in j.objects('records'))
          (type: r.str('type') ?? 'A', address: r.str('address') ?? '', owned: r.boolean('owned') ?? false),
      ];
  final String hostname;
  final List<({String tokenUuid, String name, String zone})> providers;

  /// Owned records were made by Coolify, which may then also delete them.
  final List<({String type, String address, bool owned})> records;
}

class ServiceDns {
  ServiceDns(Json j)
    : addresses = {
        ?j.str('default_address'),
        for (final a in j['public_addresses'] is List ? j['public_addresses'] as List : const []) '$a',
      },
      hosts = [for (final h in j.objects('hostnames')) DnsHost(h)];
  final Set<String> addresses;
  final List<DnsHost> hosts;
}

final dnsZonesProvider = FutureProvider.autoDispose<List<DnsZone>>(
  (ref) async => [for (final j in await ref.watch(apiProvider).getList('/dns/zones')) DnsZone(j)],
);

final serviceDnsProvider = FutureProvider.autoDispose.family<ServiceDns, String>(
  (ref, uuid) async => ServiceDns(await ref.watch(apiProvider).getObject('/services/$uuid/dns')),
);

final serviceDnsWriterProvider = Provider<ServiceDnsWriter>((ref) {
  final c = ref.watch(sessionProvider.select((s) => s.value?.active));
  if (c == null) throw const ApiException(ApiErrorKind.unauthenticated, 'Sign in first.');
  final api = ApiClient(baseUrl: c.baseUrl, token: c.token, adapter: _ConflictAdapter());
  ref.onDispose(api.close);
  return ServiceDnsWriter(api);
});

class ServiceDnsWriter {
  const ServiceDnsWriter(this._api);
  final ApiClient _api;

  /// A record that points elsewhere fails with [ApiException.conflicts], which has what [replace] needs.
  Future<void> create(String uuid, Json body) => _api.post('/services/$uuid/dns', body: body);
  Future<void> replace(String uuid, Json body) => _api.post('/services/$uuid/dns/replace', body: body);

  /// Returns what happened to the record, in Coolify's words.
  Future<String> release(String uuid, String host, {required bool deleteRecord}) async {
    final r = await _api.delete(
      '/services/$uuid/dns/${Uri.encodeComponent(host)}',
      query: {'delete_record': '$deleteRecord'},
    );
    return r is Map<String, dynamic> ? r.str('message') ?? 'Done' : 'Done';
  }
}

/// A DNS answer 409 has one `conflict`, and the app's client only keeps a list called `conflicts`.
class _ConflictAdapter implements HttpClientAdapter {
  final _inner = IOHttpClientAdapter(createHttpClient: () => HttpClient()..idleTimeout = const Duration(seconds: 20));

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? body, Future<void>? cancel) async {
    final r = await _inner.fetch(options, body, cancel);
    if (r.statusCode != 409) return r;
    final all = await r.stream.fold(BytesBuilder(), (b, part) => b..add(part));
    var out = all.takeBytes();
    try {
      if (jsonDecode(utf8.decode(out)) case {'conflict': final Map conflict, 'message': final Object message}) {
        out = utf8.encode(
          jsonEncode({
            'message': message,
            'conflicts': [conflict],
          }),
        );
      }
    } on FormatException {
      // Not JSON: passed on as it came.
    }
    return ResponseBody.fromBytes(out, 409, headers: {...r.headers}..remove('content-length'));
  }

  @override
  void close({bool force = false}) => _inner.close(force: force);
}
