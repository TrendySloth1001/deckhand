import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../../core/format/format.dart';

/// What something costs, as the provider tells it.
class CloudPrice {
  const CloudPrice(this.amount, this.currency, {this.per = 'month', this.first});
  final double amount;
  final String currency;
  final String per;

  /// What the first period costs, when that differs.
  final double? first;

  CloudPrice plusPercent(int extra) => CloudPrice(amount * (1 + extra / 100), currency, per: per, first: first);

  String _money(double v) => switch (currency) {
    'EUR' => '€${v.toStringAsFixed(2)}',
    'USD' => '\$${v.toStringAsFixed(2)}',
    _ => '${v.toStringAsFixed(2)} $currency',
  };

  String get text => first == null || first == amount
      ? '${_money(amount)} a $per'
      : '${_money(first!)} for the first $per, then ${_money(amount)} a $per';
}

class CloudPlace {
  const CloudPlace(this.id, this.label);
  final Object id;
  final String label;
}

class CloudSize {
  const CloudSize(this.id, this.label, {this.specs, this.arch, this.price, this.priceByPlace, this.places});
  final Object id;
  final String label;
  final String? specs;
  final String? arch;
  final CloudPrice? price;
  final Map<Object, CloudPrice>? priceByPlace;

  /// Where it can be had; null means everywhere.
  final Set<Object>? places;

  /// An empty list of places means sold out everywhere.
  bool isIn(Object? place) => places == null || (place == null ? places!.isNotEmpty : places!.contains(place));

  /// What it has and costs, for a list to choose from.
  String about(Object? place) => [?specs, priceIn(place)?.text ?? 'Price depends on the place'].join('\n');
  CloudPrice? priceIn(Object? place) => priceByPlace?[place] ?? price;
}

class CloudImage {
  const CloudImage(this.id, this.label, {this.arch, this.places});
  final Object id;
  final String label;
  final String? arch;
  final Set<Object>? places;

  bool fits(CloudSize? size, Object? place) =>
      (arch == null || size?.arch == null || arch == size!.arch) &&
      (place == null || places == null || places!.isEmpty || places!.contains(place));
}

/// Something that can be attached to a new server, such as an SSH key of the provider account.
class CloudExtra {
  const CloudExtra(this.id, this.label, {this.help});
  final Object id;
  final String label;
  final String? help;
}

/// A yes or no setting of a provider.
class CloudSwitch {
  const CloudSwitch(this.field, this.label, {this.initial = false, this.help, this.extraPercent, this.extraCost});
  final String field;
  final String label;
  final bool initial;
  final String? help;

  /// How much it adds to the price, when the provider says so.
  final int? extraPercent;

  /// Words for what it adds when the amount is not known, for example "weekly backups".
  final String? extraCost;
}

/// How one provider names things, and where its lists are.
enum CloudProvider {
  hetzner(
    'Hetzner',
    'Create a server in Hetzner Cloud.',
    place: ('location', 'Location'),
    size: ('server_type', 'Server type'),
    image: ('image', 'Image'),
    lists: ['locations', 'server-types', 'images'],
    extras: {
      'hetzner_ssh_key_ids': ('ssh-keys', 'Extra SSH keys'),
      'hetzner_firewall_ids': ('firewalls', 'Firewalls'),
      'hetzner_network_ids': ('networks', 'Private networks'),
    },
    switches: [
      CloudSwitch('enable_ipv4', 'Enable IPv4', initial: true),
      CloudSwitch('enable_ipv6', 'Enable IPv6', initial: true),
      CloudSwitch(
        'enable_backups',
        'Enable Hetzner backups',
        help: 'Adds 20% to the price of the server.',
        extraPercent: 20,
      ),
    ],
  ),
  digitalocean(
    'DigitalOcean',
    'Create a new Droplet.',
    place: ('region', 'Region'),
    size: ('size', 'Size'),
    image: ('image', 'Image'),
    lists: ['regions', 'sizes', 'images'],
    extras: {'digitalocean_ssh_key_ids': ('ssh-keys', 'Extra SSH keys')},
    switches: [
      CloudSwitch('enable_ipv6', 'Enable IPv6', initial: true),
      CloudSwitch('monitoring', 'Enable DigitalOcean monitoring', initial: true),
    ],
  ),
  vultr(
    'Vultr',
    'Create a server in Vultr Cloud.',
    place: ('region', 'Region'),
    size: ('plan', 'Plan'),
    image: ('os_id', 'Operating system'),
    lists: ['regions', 'plans', 'os'],
    extras: {'vultr_ssh_key_ids': ('ssh-keys', 'Extra SSH keys')},
    switches: [
      CloudSwitch('enable_ipv6', 'Enable IPv6', initial: true),
      CloudSwitch('disable_public_ipv4', 'Disable public IPv4'),
    ],
  ),
  hostinger(
    'Hostinger',
    'Buy a new VPS.',
    place: ('data_center_id', 'Data center'),
    size: ('item_id', 'Plan and billing period'),
    image: ('template_id', 'Operating system'),
    lists: ['data-centers', 'catalog', 'templates'],
    extras: {'public_key_ids': ('ssh-keys', 'Extra SSH keys')},
    switches: [
      CloudSwitch(
        'enable_backups',
        'Enable weekly Hostinger backups',
        help: 'Costs extra. Check the price at Hostinger first.',
        extraCost: 'weekly backups',
      ),
    ],
    cloudInit: false,
  );

  const CloudProvider(
    this.label,
    this.about, {
    required this.place,
    required this.size,
    required this.image,
    required this.lists,
    required this.extras,
    required this.switches,
    this.cloudInit = true,
  });

  final String label;
  final String about;

  /// The field name in the API, and the words on the screen.
  final (String, String) place, size, image;
  final List<String> lists;
  final Map<String, (String, String)> extras;
  final List<CloudSwitch> switches;

  /// Hostinger has post-install scripts in the account instead.
  final bool cloudInit;
}

class CloudCatalog {
  const CloudCatalog({
    required this.places,
    required this.sizes,
    required this.images,
    required this.extras,
    this.scripts = const [],
    this.unread = const {},
  });
  final List<CloudPlace> places;
  final List<CloudSize> sizes;
  final List<CloudImage> images;

  /// By API field.
  final Map<String, List<CloudExtra>> extras;
  final List<CloudExtra> scripts;

  /// Optional lists that this token may not read, by their name at the provider.
  final Set<String> unread;
}

const postInstallScripts = 'post-install-scripts';

typedef CatalogKey = (CloudProvider provider, String tokenUuid);

final cloudCatalogProvider = FutureProvider.autoDispose.family<CloudCatalog, CatalogKey>((ref, key) async {
  final (p, token) = key;
  final api = ref.watch(apiProvider);
  Future<List<Json>> load(String list) => api.getList('/${p.name}/$list', query: {'cloud_provider_token_uuid': token});
  final lists = await Future.wait([for (final l in p.lists) load(l)]);
  // Some tokens can't read these, and nobody needs them to create a server.
  final unread = <String>{};
  Future<List<Json>> tryLoad(String list) async {
    try {
      return await load(list);
    } on ApiException {
      unread.add(list);
      return const [];
    }
  }

  final extraLists = await Future.wait([for (final e in p.extras.values) tryLoad(e.$1)]);
  final scripts = p == CloudProvider.hostinger ? await tryLoad(postInstallScripts) : const <Json>[];
  return CloudCatalog(
    places: [for (final j in lists[0]) ?_place(p, j)],
    sizes: [for (final j in lists[1]) ..._sizes(p, j)],
    images: [for (final j in lists[2]) ?_image(p, j)],
    extras: {for (final (i, field) in p.extras.keys.indexed) field: _extras(extraLists[i])},
    scripts: _extras(scripts),
    unread: unread,
  );
});

/// Creates the server. Returns its uuid, or null and a [String] to show when the provider isn't done yet.
Future<(String? uuid, String? message)> createCloudServer(ApiClient api, CloudProvider p, Json body) async {
  // Waiting for a new server's address can take minutes.
  final r = await api.post('/servers/${p.name}', body: body, timeout: const Duration(minutes: 4));
  if (r is! Map) return (null, null);
  return (r['uuid'] as String?, r['message'] as String?);
}

CloudPlace? _place(CloudProvider p, Json j) {
  final id = j['slug'] ?? (p == CloudProvider.hetzner ? j['name'] : j['id']);
  if (id == null || j['available'] == false) return null;
  final city = j.str('city') ?? j.str('name') ?? '$id';
  final country = j.str('country') ?? (p == CloudProvider.hostinger ? j.str('location')?.toUpperCase() : null);
  return CloudPlace(id as Object, [city, ?country].join(', '));
}

String _specs(num? cpus, num? memoryGb, num? diskGb) => [
  if (cpus != null) count(cpus.toInt(), 'CPU'),
  if (memoryGb != null) '${memoryGb % 1 == 0 ? memoryGb.toInt() : memoryGb.toStringAsFixed(1)} GB memory',
  if (diskGb != null) '${diskGb.toInt()} GB disk',
].join(' · ');

Set<Object>? _set(Object? list) => list is List ? {for (final v in list) v as Object} : null;

List<CloudSize> _sizes(CloudProvider p, Json j) {
  switch (p) {
    case CloudProvider.hetzner:
      final prices = {
        for (final x in j.objects('prices'))
          if (x.str('location') != null && x.object('price_monthly')?.decimal('gross') != null)
            x.str('location')! as Object: CloudPrice(x.object('price_monthly')!.decimal('gross')!, 'EUR'),
      };
      return [
        CloudSize(
          j.str('name') ?? '',
          j.str('description') ?? j.str('name') ?? '',
          specs: _specs(j.integer('cores'), j.decimal('memory'), j.integer('disk')),
          arch: j.str('architecture'),
          priceByPlace: prices,
          // Prices also name places where it is sold out.
          places: j['locations'] is List
              ? {for (final x in j.objects('locations')) ?x.str('name')}
              : prices.keys.toSet(),
        ),
      ];
    case CloudProvider.digitalocean:
      if (j['available'] == false) return const [];
      final price = j.decimal('price_monthly');
      return [
        CloudSize(
          j.str('slug') ?? '',
          j.str('slug') ?? '',
          specs: _specs(j.integer('vcpus'), _gb(j.integer('memory')), j.integer('disk')),
          price: price == null ? null : CloudPrice(price, 'USD'),
          places: _set(j['regions']),
        ),
      ];
    case CloudProvider.vultr:
      final price = j.decimal('monthly_cost');
      return [
        CloudSize(
          j.str('id') ?? '',
          j.str('id') ?? '',
          specs: _specs(j.integer('vcpu_count'), _gb(j.integer('ram')), j.integer('disk')),
          price: price == null ? null : CloudPrice(price, 'USD'),
          places: _set(j['locations']),
        ),
      ];
    case CloudProvider.hostinger:
      return [
        for (final x in j.objects('prices'))
          if (x.str('id') != null)
            CloudSize(x.str('id')!, x.str('name') ?? j.str('name') ?? x.str('id')!, price: _hostingerPrice(x)),
      ];
  }
}

double? _gb(int? mb) => mb == null ? null : mb / 1024;

/// Hostinger counts in cents, and a plan can run for several months or years.
CloudPrice? _hostingerPrice(Json x) {
  final cents = x.integer('price');
  if (cents == null) return null;
  final n = x.integer('period') ?? 1, unit = x.str('period_unit') ?? 'month', first = x.integer('first_period_price');
  return CloudPrice(
    cents / 100,
    x.str('currency') ?? '',
    per: n == 1 ? unit : '$n-$unit period',
    first: first == null ? null : first / 100,
  );
}

CloudImage? _image(CloudProvider p, Json j) {
  if (j['deprecated'] == true) return null;
  final id = p == CloudProvider.digitalocean ? j['slug'] ?? j['id'] : j['id'];
  if (id == null) return null;
  final name = j.str('description') ?? j.str('name') ?? '$id';
  return switch (p) {
    CloudProvider.hetzner => CloudImage(id as Object, name, arch: j.str('architecture')),
    CloudProvider.digitalocean => CloudImage(
      id as Object,
      [?j.str('distribution'), j.str('name') ?? '$id'].join(' '),
      places: _set(j['regions']),
    ),
    _ => CloudImage(id as Object, j.str('name') ?? name),
  };
}

List<CloudExtra> _extras(List<Json> list) => [
  for (final j in list)
    if (j['id'] != null) CloudExtra(j['id'] as Object, j.str('name') ?? '${j['id']}', help: j.str('ip_range')),
];
