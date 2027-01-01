import 'dart:convert';

List<String> splitDomains(String? text) => [
  for (final d in (text ?? '').split(RegExp(r'[,\s]+')))
    if (d.isNotEmpty) d,
];

/// JSON that Coolify sends either as it is or as text.
Object? decodedJson(Object? v) {
  if (v is! String) return v;
  try {
    return jsonDecode(v);
  } on FormatException {
    return null;
  }
}

/// The ports of domains that don't go to the application's own port.
/// Coolify sends domains without them, and forgets every port that a saved list leaves out.
class DomainPorts {
  DomainPorts(Object? raw)
    : _ports = switch (decodedJson(raw)) {
        final Map m => {for (final e in m.entries) '${e.key}': ?int.tryParse('${e.value}')},
        _ => const {},
      };
  final Map<String, int> _ports;

  int? of(String domain) => _ports[domain];

  /// The domain as the API takes it.
  String put(String domain) {
    final port = of(domain), uri = Uri.tryParse(domain);
    return port == null || uri == null || uri.hasPort ? domain : uri.replace(port: port).toString();
  }
}

String withoutPort(String url) {
  final uri = Uri.tryParse(url);
  return uri != null && uri.hasPort ? url.replaceFirst(':${uri.port}', '') : url;
}

/// The same address always gives the same text, however it was typed.
Set<String> sameDomains(Iterable<String> domains) => {
  for (final d in domains) (Uri.tryParse(d)?.toString() ?? d).replaceFirst(RegExp(r'/+$'), ''),
};
