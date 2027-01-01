import '../core/api.dart';
import '../core/store.dart';
import '../core/validate.dart';
import '../data/factories.dart';
import 'servers.dart';

/// Hetzner, DigitalOcean, Vultr and Hostinger. Thin: short lists, and a create that adds
/// a pretend server.
void registerCloudProviders(Api api) {
  _lists.forEach((provider, lists) {
    lists.forEach((name, rows) {
      api.get('/$provider/$name', (c) {
        final token = _token(c, provider, c.request.url.queryParameters);
        // Hostinger tokens can be made without access to these.
        if (const {'ssh-keys', 'post-install-scripts'}.contains(name) && '${token['name']}'.contains('limited')) {
          c.fail(403, '${_labels[provider]} denied access to this list.');
        }
        return rows;
      });
    });
  });
  _creates.forEach((provider, create) {
    api.post('/servers/$provider', (c) => _createServer(c, provider, create));
  });
}

const _labels = {'hetzner': 'Hetzner', 'digitalocean': 'DigitalOcean', 'vultr': 'Vultr', 'hostinger': 'Hostinger'};
const _tokenRules = {
  'cloud_provider_token_uuid': 'required_without:cloud_provider_token_id|string',
  'cloud_provider_token_id': 'required_without:cloud_provider_token_uuid|string',
};

Row _token(Ctx c, String provider, Map<String, Object?> data) {
  validate(data, _tokenRules);
  final uuid = data['cloud_provider_token_uuid'] ?? data['cloud_provider_token_id'];
  return c.store.cloudTokens.where((row) => row['uuid'] == uuid && row['provider'] == provider).firstOrNull ??
      c.fail(404, '${_labels[provider]} cloud provider token not found.');
}

Object? _createServer(
  Ctx c,
  String provider,
  ({String idField, Map<String, String> rules, List<String> needDeploy}) create,
) {
  c.requireJson();
  final rules = {
    ..._tokenRules,
    ...create.rules,
    'name': 'nullable|string|max:253',
    'private_key_uuid': 'required|string',
    'instant_validate': 'nullable|boolean',
  };
  validate(c.body, rules, allowed: rules.keys);
  if (create.needDeploy.any(c.filled)) {
    c.requireDeploy(
      'A cloud-init script or extra SSH keys run as root on the new server, so it needs a token with the deploy permission.',
    );
  }
  // Without a value it depends on the token.
  final check = c.boolean('instant_validate', c.token.can('deploy'));
  if (check) {
    c.requireDeploy(
      'Instant validation installs Docker and starts the proxy on the new server, so it needs a token with the deploy permission.',
    );
  }
  final token = _token(c, provider, c.body);
  final key =
      c.store.find(c.store.keys, c.body['private_key_uuid'] as String?) ?? c.fail(404, 'Private key not found.');
  final number = 700000 + c.store.nextId();
  final id = provider == 'vultr' ? 'example-instance-$number' : number;
  final server = newServer(
    c.store,
    name: '${c.body['name'] ?? 'new-$provider-server'}'.trim().toLowerCase(),
    ip: '192.0.2.${100 + c.store.servers.length}',
    privateKeyId: key['id'],
    reachable: false,
  );
  server.addAll({
    'cloud_provider_token_id': token['id'],
    create.idField: id,
    'unreachable_notification_sent': false,
    'validation_logs': null,
  });
  addServer(c.store, server);
  if (check) validateLater(c.store, server);
  c.audit('api.server.created', type: 'server', resource: server);
  return c.json({
    'uuid': server['uuid'],
    create.idField: id,
    'ip': server['ip'],
    if (provider == 'hostinger') 'provisioning': false,
  }, 201);
}

const _creates = {
  'hetzner': (
    idField: 'hetzner_server_id',
    rules: {
      'location': 'required|string',
      'server_type': 'required|string',
      'image': 'required|integer',
      'enable_ipv4': 'nullable|boolean',
      'enable_ipv6': 'nullable|boolean',
      'enable_backups': 'nullable|boolean',
      'hetzner_ssh_key_ids': 'nullable|array',
      'hetzner_firewall_ids': 'nullable|array',
      'hetzner_network_ids': 'nullable|array',
      'cloud_init_script': 'nullable|string',
    },
    needDeploy: ['cloud_init_script', 'hetzner_ssh_key_ids'],
  ),
  'digitalocean': (
    idField: 'digitalocean_droplet_id',
    rules: {
      'region': 'required|string',
      'size': 'required|string',
      'image': 'required',
      'enable_ipv6': 'nullable|boolean',
      'monitoring': 'nullable|boolean',
      'digitalocean_ssh_key_ids': 'nullable|array',
      'cloud_init_script': 'nullable|string',
    },
    needDeploy: ['cloud_init_script', 'digitalocean_ssh_key_ids'],
  ),
  'vultr': (
    idField: 'vultr_instance_id',
    rules: {
      'region': 'required|string',
      'plan': 'required|string',
      'os_id': 'required|integer',
      'enable_ipv6': 'nullable|boolean',
      'disable_public_ipv4': 'nullable|boolean',
      'vultr_ssh_key_ids': 'nullable|array',
      'cloud_init_script': 'nullable|string',
    },
    needDeploy: ['cloud_init_script', 'vultr_ssh_key_ids'],
  ),
  'hostinger': (
    idField: 'hostinger_virtual_machine_id',
    rules: {
      'item_id': 'required|string',
      'data_center_id': 'required|integer',
      'template_id': 'required|integer',
      'enable_backups': 'nullable|boolean',
      'public_key_ids': 'nullable|array',
      'post_install_script_id': 'nullable|integer',
    },
    needDeploy: ['post_install_script_id', 'public_key_ids'],
  ),
};

const _sshKey = {'id': 1, 'name': 'example', 'fingerprint': 'FA:KE:00:00', 'public_key': 'ssh-ed25519 FAKEPUBLICKEY'};

const _lists = <String, Map<String, List<Row>>>{
  'hetzner': {
    'locations': [
      {
        'id': 1,
        'name': 'ex1',
        'description': 'Example park 1',
        'country': 'XX',
        'city': 'Exampletown',
        'latitude': 50.0,
        'longitude': 10.0,
        'network_zone': 'eu-central',
      },
      {
        'id': 2,
        'name': 'ex2',
        'description': 'Example park 2',
        'country': 'YY',
        'city': 'Sampleville',
        'latitude': 60.0,
        'longitude': 20.0,
        'network_zone': 'eu-central',
      },
    ],
    'server-types': [
      {
        'id': 22,
        'name': 'small',
        'description': 'Small',
        'cores': 2,
        'memory': 4.0,
        'disk': 40,
        'architecture': 'x86',
        'locations': [
          {'id': 1, 'name': 'ex1', 'deprecation': null},
        ],
        'prices': [
          {
            'location': 'ex1',
            'price_hourly': {'net': '0.0060', 'gross': '0.0071'},
            'price_monthly': {'net': '3.7900', 'gross': '4.5101'},
          },
        ],
      },
      {
        'id': 23,
        'name': 'medium',
        'description': 'Medium',
        'cores': 4,
        'memory': 8.0,
        'disk': 80,
        'architecture': 'x86',
        'locations': [
          {'id': 1, 'name': 'ex1', 'deprecation': null},
        ],
        'prices': [
          {
            'location': 'ex1',
            'price_hourly': {'net': '0.0110', 'gross': '0.0131'},
            'price_monthly': {'net': '6.8000', 'gross': '8.0920'},
          },
        ],
      },
      // Has a price in both places, but is sold out in the first.
      {
        'id': 24,
        'name': 'large',
        'description': 'Large',
        'cores': 8,
        'memory': 16.0,
        'disk': 160,
        'architecture': 'x86',
        'locations': [
          {'id': 2, 'name': 'ex2', 'deprecation': null},
        ],
        'prices': [
          {
            'location': 'ex1',
            'price_hourly': {'net': '0.0220', 'gross': '0.0262'},
            'price_monthly': {'net': '13.6000', 'gross': '16.1840'},
          },
          {
            'location': 'ex2',
            'price_hourly': {'net': '0.0220', 'gross': '0.0262'},
            'price_monthly': {'net': '13.6000', 'gross': '16.1840'},
          },
        ],
      },
    ],
    'images': [
      {
        'id': 1001,
        'name': 'ubuntu-24.04',
        'description': 'Ubuntu 24.04',
        'type': 'system',
        'os_flavor': 'ubuntu',
        'os_version': '24.04',
        'architecture': 'x86',
      },
      {
        'id': 1002,
        'name': 'debian-13',
        'description': 'Debian 13',
        'type': 'system',
        'os_flavor': 'debian',
        'os_version': '13',
        'architecture': 'x86',
      },
    ],
    'ssh-keys': [_sshKey],
    'firewalls': [
      {'id': 1, 'name': 'web-only'},
    ],
    'networks': [
      {'id': 1, 'name': 'private', 'ip_range': '192.0.2.0/24'},
    ],
  },
  'digitalocean': {
    'regions': [
      {
        'slug': 'ex1',
        'name': 'Exampletown 1',
        'available': true,
        'sizes': ['s-1vcpu-1gb', 's-2vcpu-4gb'],
        'features': ['ipv6', 'monitoring'],
      },
    ],
    'sizes': [
      {
        'slug': 's-2vcpu-4gb',
        'memory': 4096,
        'vcpus': 2,
        'disk': 80,
        'transfer': 4.0,
        'price_monthly': 24.0,
        'price_hourly': 0.03571,
        'regions': ['ex1'],
        'available': true,
        'description': 'Basic',
      },
    ],
    'images': [
      {
        'id': 2001,
        'slug': 'ubuntu-24-04-x64',
        'name': '24.04 (LTS) x64',
        'distribution': 'Ubuntu',
        'public': true,
        'regions': ['ex1'],
        'status': 'available',
      },
    ],
    'ssh-keys': [_sshKey],
  },
  'vultr': {
    'regions': [
      {
        'id': 'ex1',
        'city': 'Exampletown',
        'country': 'XX',
        'continent': 'Europe',
        'options': ['ddos_protection'],
      },
    ],
    'plans': [
      {
        'id': 'vc2-2c-4gb',
        'vcpu_count': 2,
        'ram': 4096,
        'disk': 80,
        'bandwidth': 3072,
        'monthly_cost': 20,
        'type': 'vc2',
        'locations': ['ex1'],
      },
    ],
    'os': [
      {'id': 2284, 'name': 'Ubuntu 24.04 LTS x64', 'arch': 'x64', 'family': 'ubuntu'},
    ],
    'ssh-keys': [
      {
        'id': 'example-key',
        'name': 'example',
        'ssh_key': 'ssh-ed25519 FAKEPUBLICKEY',
        'date_created': '2026-01-05T09:00:00+00:00',
      },
    ],
  },
  'hostinger': {
    'data-centers': [
      {'id': 1, 'name': 'ex1', 'location': 'xx', 'city': 'Exampletown', 'continent': 'Europe'},
    ],
    'catalog': [
      {
        'id': 'example-vps-2',
        'name': 'VPS 2',
        'category': 'VPS',
        'prices': [
          {
            'id': 'example-vps-2-monthly',
            'name': 'VPS 2, billed monthly',
            'currency': 'USD',
            'price': 1299,
            'first_period_price': 899,
            'period': 1,
            'period_unit': 'month',
          },
        ],
      },
    ],
    'templates': [
      {'id': 1077, 'name': 'Ubuntu 24.04 LTS', 'description': 'Plain Ubuntu', 'documentation': null},
    ],
    'ssh-keys': [
      {'id': 1, 'name': 'example', 'key': 'ssh-ed25519 FAKEPUBLICKEY'},
    ],
    'post-install-scripts': [
      {
        'id': 1,
        'name': 'Install tools',
        'content': '#!/bin/sh\napt-get install -y htop\n',
        'created_at': '2026-02-01T10:00:00Z',
        'updated_at': '2026-02-01T10:00:00Z',
      },
    ],
  },
};
