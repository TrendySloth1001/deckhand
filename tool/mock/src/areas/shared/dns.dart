import '../../core/api.dart';
import '../../core/store.dart';
import '../../core/validate.dart';
import '../lookup.dart';

/// The DNS records that Coolify manages for the domains of a resource.
void registerDns(Api api) {
  api.get(
    '/dns/zones',
    (c) => [
      for (final zone in c.store.dnsZones)
        {
          'zone': zone['zone'],
          'account_name': zone['account_name'],
          'integration_token_uuid': (zone['_token']! as Row)['uuid'],
          'integration_token_name': (zone['_token']! as Row)['name'],
          'managed_records_count': [
            for (final resource in c.store.resources)
              for (final record in resource['_dns']! as List<Row>)
                if ('${record['hostname']}'.endsWith('${zone['zone']}')) record,
          ].length,
        },
    ],
  );
  for (final kind in [Kind.application, Kind.service]) {
    final path = '/${kind.path}/{uuid}/dns';
    List<Row> recordsOf(Row resource) => resource['_dns']! as List<Row>;

    Row? zoneOf(Ctx c, String host) =>
        c.store.dnsZones.where((zone) => host == zone['zone'] || host.endsWith('.${zone['zone']}')).firstOrNull;

    Row save(Ctx c, Row resource, String host) {
      if (!hostsOf(resource).contains(host)) {
        throw ApiError.invalid({
          'hostname': ['The hostname is not a domain of this resource.'],
        });
      }
      final zone =
          zoneOf(c, host) ??
          (throw ApiError.invalid({
            'hostname': ['No connected DNS provider has a zone for $host.'],
          }));
      recordsOf(resource).removeWhere((row) => row['hostname'] == host);
      final address = c.body['address'] as String? ?? '${c.store.serverOf(resource)['ip']}';
      final record = <String, Object?>{
        'uuid': c.store.newUuid(),
        'hostname': host,
        'type': address.contains(':') ? 'AAAA' : 'A',
        'address': address,
        'owned': true,
        'integration_token_uuid': (zone['_token']! as Row)['uuid'],
      };
      recordsOf(resource).add(record);
      return record;
    }

    api.get(path, (c) {
      final resource = findResource(c, kind);
      final ip = c.store.serverOf(resource)['ip'];
      return {
        'default_address': ip,
        'public_addresses': [ip],
        'hostnames': [
          for (final host in hostsOf(resource))
            {
              'hostname': host,
              'providers': [
                if (zoneOf(c, host) case final zone?)
                  {
                    'integration_token_uuid': (zone['_token']! as Row)['uuid'],
                    'integration_token_name': (zone['_token']! as Row)['name'],
                    'zone': zone['zone'],
                    'automatic_dns': ((zone['_token']! as Row)['metadata']! as Row)['automatic_dns'],
                    'proxied_dns': ((zone['_token']! as Row)['metadata']! as Row)['proxied_dns'],
                  },
              ],
              'records': [
                for (final record in recordsOf(resource))
                  if (record['hostname'] == host) record,
              ],
            },
        ],
      };
    });
    api.post(path, (c) {
      final resource = findResource(c, kind);
      c.requireJson();
      const rules = {
        'hostname': 'required|string|max:255',
        'integration_token_uuid': 'nullable|string',
        'address': 'nullable|string',
      };
      validate(c.body, rules, allowed: rules.keys);
      final host = '${c.body['hostname']}'.toLowerCase();
      // One made-up hostname already points somewhere else, to try the 409.
      if (host == 'checkout.example.com') {
        throw ApiError(409, {
          'message': 'A DNS record for $host already exists.',
          'conflict': {
            'record_id': 'example-record-1',
            'current': '198.51.100.99',
            'proposed': c.body['address'] ?? c.store.serverOf(resource)['ip'],
          },
        });
      }
      return c.json({'record': save(c, resource, host)}, 201);
    });
    api.post('$path/replace', (c) {
      final resource = findResource(c, kind);
      c.requireJson();
      const rules = {
        'hostname': 'required|string|max:255',
        'integration_token_uuid': 'nullable|string',
        'record_id': 'required|string',
        'current': 'required|string',
        'address': 'nullable|string',
      };
      validate(c.body, rules, allowed: rules.keys);
      return {'record': save(c, resource, '${c.body['hostname']}'.toLowerCase())};
    });
    api.delete('$path/{hostname}', (c) {
      final resource = findResource(c, kind);
      final host = c.p('hostname');
      final record = recordsOf(resource).where((row) => row['hostname'] == host).firstOrNull;
      if (record == null) {
        c.fail(404, 'No managed DNS record of this resource for $host.');
      }
      recordsOf(resource).remove(record);
      return c.boolean('delete_record', true)
          ? {'result': 'deleted', 'message': 'The DNS record was deleted.'}
          : {
              'result': 'kept',
              'message': 'The DNS record was kept: another resource uses the hostname, or delete_record was false.',
            };
    });
  }
}
