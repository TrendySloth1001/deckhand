import 'dart:convert';

import '../core/store.dart';
import 'factories.dart';

/// Coolify keeps public domains without their port, and the ports in a map next to them.
({String? domains, Map<String, int>? ports}) splitPorts(String? domains, [Object? existing]) {
  final ports = <String, int>{};
  final plain = <String>[];
  for (final url in (domains ?? '').split(',').map((url) => url.trim()).where((url) => url.isNotEmpty)) {
    final uri = Uri.parse(url);
    final bare = uri.hasPort ? url.replaceFirst(':${uri.port}', '') : url;
    plain.add(bare);
    final port = uri.hasPort ? uri.port : (existing is Map ? existing[bare] : null);
    if (port is int) ports[bare] = port;
  }
  return (domains: plain.isEmpty ? null : plain.join(','), ports: ports.isEmpty ? null : ports);
}

/// The services of a Compose file as this pretend server writes them, with their images.
Map<String, String> composeImages(Row app) => {
  for (final m in RegExp(
    r"^  ([\w.-]+):\n    image: '([^']+)'",
    multiLine: true,
  ).allMatches('${app['docker_compose_raw'] ?? ''}'))
    m[1]!: m[2]!,
};

bool isDatabaseImage(String image) =>
    databaseImages.values.any((known) => known.split(':').first == image.split(':').first);

/// The labels for the proxy. Coolify stores the ones it makes as plain text.
String proxyLabels(Row app) {
  final settings = app['_settings']! as Row;
  final name = app['name'];
  return [
    'traefik.enable=true',
    for (final (i, url) in '${app['fqdn'] ?? ''}'.split(',').where((url) => url.isNotEmpty).indexed)
      'traefik.http.routers.http-$i-$name.rule=Host(`${Uri.parse(url).host}`)',
    if (settings['is_force_https_enabled'] == true)
      'traefik.http.middlewares.redirect-to-https.redirectscheme.scheme=https',
    if (app['redirect'] != 'both')
      'traefik.http.middlewares.redirect-to-${app['redirect']}.redirectregex.permanent=${settings['is_permanent_redirect_enabled']}',
    if (app['is_http_basic_auth_enabled'] == true) 'traefik.http.middlewares.http-basic-auth-$name.basicauth=true',
  ].join('\n');
}

/// The labels that somebody wrote are stored in base64.
String storedLabels(String labels) => base64Encode(utf8.encode(labels));
