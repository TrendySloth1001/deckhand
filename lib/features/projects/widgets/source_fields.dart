import '../../../core/api/json.dart';
import '../../../ui/ui.dart';
import '../data/git_sources.dart';

/// Groups of fields, as on the website's settings page for a source.
typedef SourceFields = ({List<FieldSpec> general, List<FieldSpec> connection});

/// [creating] leaves out of the required fields what Coolify fills in by itself.
SourceFields sourceFields(
  GitProvider provider, {
  List<PrivateKeyItem> keys = const [],
  bool creating = false,
  bool secretsHidden = false,
}) {
  final hidden = secretsHidden ? 'Hidden. Your token may not read secrets.' : 'Not set';
  FieldSpec secret(String key, String label, {bool required = false, String? help}) => FieldSpec(
    key,
    label,
    kind: FieldKind.secret,
    // Coolify keeps the old secret when none is sent, so a hidden one must not block the form.
    required: required && !secretsHidden,
    help: help,
    emptyText: hidden,
  );
  final endpoint = [
    FieldSpec(
      'html_url',
      provider == GitProvider.gitlab ? 'GitLab URL' : 'HTML URL',
      required: true,
      validate: _checkUrl,
      copyable: true,
    ),
    FieldSpec(
      'api_url',
      'API URL',
      required: !creating,
      validate: _checkUrl,
      help: creating ? 'Leave it empty to use the usual address.' : null,
      copyable: true,
    ),
    const FieldSpec('custom_user', 'SSH user', required: true),
    const FieldSpec('custom_port', 'SSH port', kind: FieldKind.number, required: true, validate: _checkPort),
  ];
  const everyone = FieldSpec(
    'is_system_wide',
    'System wide',
    kind: FieldKind.toggle,
    help: 'Every team on this Coolify can use it.',
  );
  const name = FieldSpec('name', 'Name', required: true);
  return switch (provider) {
    GitProvider.github => (
      general: [
        name,
        const FieldSpec('organization', 'Organization', emptyText: 'Personal account'),
        everyone,
        ...endpoint,
      ],
      connection: [
        const FieldSpec('app_id', 'App ID', kind: FieldKind.number, required: true),
        const FieldSpec('installation_id', 'Installation ID', kind: FieldKind.number, required: true),
        const FieldSpec('client_id', 'Client ID', required: true),
        secret('client_secret', 'Client secret', required: true),
        secret('webhook_secret', 'Webhook secret', required: true),
        FieldSpec(
          'private_key_uuid',
          'Private key',
          kind: FieldKind.select,
          required: creating,
          help: 'The key made for this app on GitHub.',
          options: [for (final k in keys) Option(k.uuid, k.name)],
        ),
      ],
    ),
    GitProvider.gitlab => (
      general: [name, everyone, ...endpoint],
      connection: [
        const FieldSpec('client_id', 'Application ID'),
        secret('client_secret', 'Application secret'),
        const FieldSpec(
          'group_name',
          'Group name',
          help: 'Group names with commas between them, to show only their repositories.',
          emptyText: 'All groups',
        ),
        secret(
          'webhook_token',
          'Webhook secret token',
          help: creating ? 'Leave it empty to get a generated one.' : 'Set the same token in the GitLab webhook.',
        ),
        const FieldSpec('redirect_uri', 'Redirect address', validate: _checkUrl, copyable: true),
      ],
    ),
    GitProvider.gitea => (
      general: [
        name,
        const FieldSpec('organization', 'Organization', emptyText: 'Personal account'),
        everyone,
        ...endpoint,
      ],
      connection: [
        const FieldSpec('client_id', 'Client ID'),
        secret('client_secret', 'Client secret'),
        secret('webhook_secret', 'Webhook secret'),
        const FieldSpec('redirect_uri', 'Redirect address', copyable: true),
      ],
    ),
  };
}

/// The source's values under the names the form uses.
Map<String, Object?> sourceValues(GitSource source, List<PrivateKeyItem> keys) {
  final v = source.values;
  final keyId = v.integer('private_key_id');
  return {
    for (final key in const [
      'name',
      'organization',
      'html_url',
      'api_url',
      'custom_user',
      'client_id',
      'client_secret',
      'webhook_secret',
      'webhook_token',
      'group_name',
      'redirect_uri',
    ])
      key: v.str(key),
    for (final key in const ['custom_port', 'app_id', 'installation_id']) key: v.integer(key),
    'is_system_wide': v.boolean('is_system_wide'),
    'private_key_uuid': keyId == null ? null : keys.where((k) => k.id == keyId).firstOrNull?.uuid,
  };
}

String? _checkUrl(Object? v) {
  if (v is! String) return null;
  final uri = Uri.tryParse(v);
  return uri == null || !uri.scheme.startsWith('http') || uri.host.isEmpty ? 'Enter a full address.' : null;
}

String? _checkPort(Object? v) => v is num && (v < 1 || v > 65535) ? 'Enter a port from 1 to 65535.' : null;
