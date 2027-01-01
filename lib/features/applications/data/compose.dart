import 'dart:convert';

import 'domains.dart';

/// One service of a Compose file, and the domains that are saved for it.
class ComposeService {
  const ComposeService(this.name, this.domains, this.redirect, {this.inFile = true, this.isDatabase = false});
  final String name;
  final List<String> domains;
  final String? redirect;

  /// False when domains are saved under a name that the Compose file doesn't have.
  /// Coolify drops them the next time any domain is saved.
  final bool inFile;

  /// Coolify takes no preview domains for these.
  final bool isDatabase;

  ComposeService withPorts(DomainPorts ports) =>
      ComposeService(name, [...domains.map(ports.put)], redirect, inFile: inFile, isDatabase: isDatabase);
}

/// Applications send a map by service name as text, and previews send a list.
List<ComposeService> parseComposeDomains(Object? raw) {
  ComposeService one(String name, Object? v) => ComposeService(
    name,
    splitDomains(v is Map ? v['domain']?.toString() : v?.toString()),
    v is Map ? v['redirect']?.toString() : null,
  );
  return switch (decodedJson(raw)) {
    final Map m => [for (final e in m.entries) one('${e.key}', e.value)],
    final List l => [
      for (final e in l)
        if (e is Map) one('${e['name']}', e),
    ],
    _ => const [],
  };
}

/// The services of a Compose file with the domains that are [saved] for them.
/// Older versions of Coolify saved the domains of `my-app` under `my_app`, so those belong together.
List<ComposeService> composeServicesOf(String? yaml, List<ComposeService> saved) {
  final images = composeServiceImages(yaml ?? '');
  // A token that can't read the file still sees the saved names.
  if (images.isEmpty) return saved;
  String plain(String name) => name.replaceAll(RegExp('[-.]'), '_');
  final left = [...saved];
  final found = <ComposeService>[];
  for (final MapEntry(key: name, value: image) in images.entries) {
    final mine = [
      ...left.where((s) => s.name == name),
      ...left.where((s) => plain(s.name) == plain(name) && !images.containsKey(s.name)),
    ];
    final best = mine.where((s) => s.domains.isNotEmpty).firstOrNull ?? mine.firstOrNull;
    left.remove(best);
    found.add(
      ComposeService(
        name,
        best?.domains ?? const [],
        best?.redirect ?? mine.map((s) => s.redirect).nonNulls.firstOrNull,
        isDatabase: _isDatabase(image),
      ),
    );
  }
  return [
    ...found,
    for (final s in left)
      if (s.domains.isNotEmpty) ComposeService(s.name, s.domains, s.redirect, inFile: false),
  ];
}

const _databases = {
  'postgres',
  'mysql',
  'mariadb',
  'mongo',
  'redis',
  'memcached',
  'couchdb',
  'neo4j',
  'influxdb',
  'postgis/postgis',
  'pgvector/pgvector',
  'clickhouse/clickhouse-server',
  'eqalpha/keydb',
  'bitnami/postgresql',
  'bitnami/mysql',
  'bitnami/mariadb',
  'bitnami/mongodb',
  'bitnami/redis',
};

bool _isDatabase(String? image) => _databases.contains(
  image
      ?.split('@')
      .first
      .replaceFirst(RegExp(r':[^/]*$'), '')
      .replaceFirst(RegExp(r'^docker\.io/'), '')
      .replaceFirst(RegExp('^library/'), ''),
);

/// The names under `services:` in a Compose file, with their images. Enough for that, without a YAML library.
Map<String, String?> composeServiceImages(String yaml) {
  final images = <String, String?>{};
  var inside = false;
  int? indent, inner;
  String? name;
  for (final line in const LineSplitter().convert(yaml)) {
    final text = line.trimLeft();
    if (text.isEmpty || text.startsWith('#')) continue;
    final depth = line.length - text.length;
    if (depth == 0) {
      inside = text.startsWith('services:');
      indent = null;
      continue;
    }
    if (!inside) continue;
    indent ??= depth;
    if (depth == indent) {
      name = RegExp(r'''^["']?([A-Za-z0-9._-]+)["']?\s*:''').firstMatch(text)?[1];
      inner = null;
      if (name != null) images[name] = null;
    } else if (name != null) {
      inner ??= depth;
      final image = RegExp(r'''^image:\s*["']?([^\s"']+)''').firstMatch(text);
      if (image != null && depth == inner) images[name] = image[1];
    }
  }
  return images;
}
