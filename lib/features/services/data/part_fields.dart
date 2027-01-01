import '../../../core/api/json.dart';
import '../../../ui/ui.dart';
import 'service.dart';

List<FieldSpec> detailFields({required bool imageRequired}) => [
  const FieldSpec('human_name', 'Name', hint: 'A name people can read'),
  const FieldSpec('description', 'Description'),
  FieldSpec(
    'image',
    'Image',
    required: imageRequired,
    copyable: true,
    help: 'Changing the image of a part that stores data can damage that data.',
  ),
];

const domainFields = [
  FieldSpec(
    'url',
    'Domains',
    kind: FieldKind.multiline,
    hint: 'https://app.example.com',
    help: 'Full addresses, one per line. Add a port to send a domain to that port in the container.',
    validate: _links,
    emptyText: 'No domains',
  ),
  FieldSpec(
    'noindex_domains',
    'Hidden from search engines',
    kind: FieldKind.multiline,
    help: 'Those of the domains above that search engines should leave out, one per line.',
    validate: _links,
    emptyText: 'None',
  ),
  FieldSpec(
    'redirect',
    'www redirect',
    kind: FieldKind.select,
    options: [
      Option('both', 'No redirect'),
      Option('www', 'Redirect to www'),
      Option('non-www', 'Redirect to non-www'),
    ],
  ),
  FieldSpec(
    'is_force_https_enabled',
    'Redirect HTTP to HTTPS',
    kind: FieldKind.toggle,
    help: 'Turn off only if Cloudflare Tunnel or another proxy connects to Coolify over HTTP.',
  ),
  FieldSpec(
    'is_permanent_redirect_enabled',
    'Permanent redirects',
    kind: FieldKind.toggle,
    help: 'Better for search engines, but browsers remember them. Turn off while you test a redirect.',
  ),
];

String? _links(Object? v) {
  final bad = splitList(v as String?).where((l) => !isWebLink(l)).firstOrNull;
  return bad == null ? null : '"$bad" is not a full address. Start with https://';
}

Map<String, Object?> domainValues(ServicePart part) {
  final hidden = part.json['noindex_domains'];
  return {
    'url': splitList(part.domains).join('\n'),
    'noindex_domains': (hidden is List ? hidden.map((e) => '$e') : splitList(hidden?.toString())).join('\n'),
    'redirect': part.json.str('redirect') ?? 'both',
    'is_force_https_enabled': part.json.boolean('is_force_https_enabled'),
    'is_permanent_redirect_enabled': part.json.boolean('is_permanent_redirect_enabled'),
  };
}

/// The form has one domain per line; the API wants commas in one field and a list in the other.
Map<String, Object?> domainChanges(Map<String, Object?> form) {
  final urls = splitList(form['url'] as String?);
  return {
    ...form,
    if (form.containsKey('url')) 'url': urls.isEmpty ? null : urls.join(','),
    if (form.containsKey('noindex_domains')) 'noindex_domains': splitList(form['noindex_domains'] as String?),
  };
}

const _excluded = FieldSpec(
  'exclude_from_status',
  'Exclude from service status',
  kind: FieldKind.toggle,
  help: 'The service then counts as healthy even if this part is stopped.',
);
const _logDrain = FieldSpec(
  'is_log_drain_enabled',
  'Send logs to drain',
  kind: FieldKind.toggle,
  help: 'A log drain must be set up on the server first.',
);

const applicationAdvancedFields = [
  FieldSpec('is_gzip_enabled', 'Gzip compression', kind: FieldKind.toggle),
  FieldSpec(
    'is_stripprefix_enabled',
    'Strip path prefixes',
    kind: FieldKind.toggle,
    help: 'Removes the path of the domain from the address before the container gets it.',
  ),
  _excluded,
  _logDrain,
  FieldSpec(
    'max_restart_count',
    'Max restart count',
    kind: FieldKind.number,
    required: true,
    validate: _notNegative,
    help: 'Coolify stops the container after this many restarts. 0 means no limit.',
  ),
  FieldSpec(
    'traefik_certificate_resolver',
    'Certificate resolver',
    help: 'Empty uses the server setting. Enter none to use your own certificates.',
    emptyText: 'Server setting',
  ),
];

const databaseAdvancedFields = [_excluded, _logDrain];

const publicFields = [
  FieldSpec(
    'is_public',
    'Public',
    kind: FieldKind.toggle,
    help: 'Anyone who can reach the server can then try to sign in to this database.',
  ),
  FieldSpec('public_port', 'Public port', kind: FieldKind.number, hint: '5432', validate: _port),
  FieldSpec(
    'public_port_timeout',
    'Proxy timeout in seconds',
    kind: FieldKind.number,
    validate: _positive,
    help: 'How long a quiet connection stays open.',
    emptyText: 'Default',
  ),
];

String? _whole(Object? v, int min, int max, String text) => v is num && (v is! int || v < min || v > max) ? text : null;
String? _port(Object? v) => _whole(v, 1, 65535, 'Use a port from 1 to 65535.');
String? _positive(Object? v) => _whole(v, 1, 1 << 31, 'Use a whole number of 1 or more.');
String? _notNegative(Object? v) => _whole(v, 0, 1 << 31, 'Use a whole number of 0 or more.');
