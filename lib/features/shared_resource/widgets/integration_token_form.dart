import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../ui/ui.dart';
import '../data/integration_tokens.dart';

const _meta = 'metadata.';

/// Settings that Coolify takes but never sends back, such as a base address.
List<FieldSpec> _metadataFields(TokenProvider p, {required bool editing}) {
  final keep = editing ? ' Leave empty to keep it.' : '';
  final timeout = FieldSpec(
    '${_meta}timeout',
    'Request timeout',
    kind: FieldKind.number,
    hint: '10',
    help: 'Seconds to wait for each request.$keep',
    validate: (v) => v == null || v is num && v >= 1 && v <= 300 ? null : 'Use 1 to 300 seconds.',
  );
  return switch (p) {
    TokenProvider.infisical => [
      FieldSpec(
        '${_meta}client_id',
        'Client ID',
        required: !editing,
        help: 'Of a machine identity with Universal Auth and read access.$keep',
      ),
      FieldSpec(
        '${_meta}base_url',
        'Base URL',
        required: !editing,
        hint: 'https://app.infisical.com',
        help: editing ? keep.trim() : null,
      ),
      timeout,
    ],
    TokenProvider.vault => [
      FieldSpec(
        '${_meta}base_url',
        'Base URL',
        required: !editing,
        hint: 'https://vault.example.com:8200',
        help: editing ? keep.trim() : null,
      ),
      FieldSpec(
        '${_meta}namespace',
        'Namespace',
        hint: 'admin/team-a',
        help: 'Only for Vault Enterprise and HCP Vault.$keep',
      ),
      timeout,
    ],
    _ => const [],
  };
}

const _cloudflareFields = [
  FieldSpec('dns', 'DNS', kind: FieldKind.toggle, help: 'Manage Cloudflare DNS records.'),
  FieldSpec('tunnel', 'Cloudflare Tunnel', kind: FieldKind.toggle, help: 'Make tunnels for server SSH. Needs DNS too.'),
  FieldSpec(
    'automatic_dns',
    'Make DNS records automatically',
    kind: FieldKind.toggle,
    help: 'When a new domain matches exactly one token.',
  ),
  FieldSpec(
    'proxied_dns',
    'Use the Cloudflare proxy',
    kind: FieldKind.toggle,
    help: "New records hide the server's address. Records that exist stay as they are.",
  ),
];

String _tokenHelp(TokenProvider p) => switch (p) {
  TokenProvider.cloudflare => 'Needs Zone DNS Edit and Zone Read. For tunnels also Account Cloudflare Tunnel Edit.',
  TokenProvider.doppler => 'Use a read-only service token, which starts with dp.st.',
  TokenProvider.infisical => 'The client secret of the machine identity.',
  TokenProvider.vault => 'Needs read access to your KV v2 secrets. Deployments fail when it expires.',
};

/// Turns form values into what the API takes.
Json _body(Map<String, Object?> v, TokenProvider p, {IntegrationToken? token}) {
  final metadata = {
    for (final e in v.entries)
      if (e.key.startsWith(_meta) && e.value != null) e.key.substring(_meta.length): e.value,
  };
  final body = <String, Object?>{
    for (final k in ['name', 'token', 'automatic_dns', 'proxied_dns'])
      if (v[k] != null) k: v[k],
    if (metadata.isNotEmpty) 'metadata': metadata,
  };
  if (p == TokenProvider.cloudflare && (v.containsKey('dns') || v.containsKey('tunnel'))) {
    final tunnel = v['tunnel'] ?? token?.capabilities.contains('tunnel') ?? false;
    final dns = v['dns'] ?? token?.capabilities.contains('dns') ?? false;
    if (tunnel == false && dns == false) throw const FormatException('Turn on DNS or Cloudflare Tunnel.');
    body['capabilities'] = ['dns', if (tunnel == true) 'tunnel'];
  }
  return body;
}

Future<void> addIntegrationToken(BuildContext context, WidgetRef ref) async {
  final repository = ref.read(integrationTokenRepositoryProvider);
  final picked = await pickOption<TokenProvider>(
    context,
    title: 'Provider',
    options: [
      for (final p in TokenProvider.values)
        Option(p, p.label, help: p == TokenProvider.cloudflare ? 'DNS and tunnels' : 'Secrets for variables'),
    ],
  );
  if (picked == null || !context.mounted) return;
  final p = picked.value;
  final ok = await showFormSheet(
    context,
    title: 'Add ${p.label}',
    subtitle: 'Coolify checks the token before it saves it.',
    saveLabel: 'Add',
    changesOnly: false,
    initial: const {'dns': true, 'automatic_dns': true, '${_meta}base_url': null},
    fields: [
      const FieldSpec('name', 'Name', required: true, hint: 'Production'),
      ..._metadataFields(p, editing: false),
      FieldSpec(
        'token',
        p == TokenProvider.infisical ? 'Client secret' : 'Token',
        kind: FieldKind.secret,
        required: true,
        help: _tokenHelp(p),
      ),
      if (p == TokenProvider.cloudflare) ..._cloudflareFields,
    ],
    onSave: (v) async => repository.create({..._body(v, p), 'provider': p.name}),
  );
  if (!ok || !context.mounted) return;
  ref.invalidate(integrationTokensProvider);
  toast(context, 'Token added', tone: Tone.success);
}

Future<void> editIntegrationToken(BuildContext context, WidgetRef ref, IntegrationToken token) async {
  final p = token.provider;
  final repository = ref.read(integrationTokenRepositoryProvider);
  final ok = await showFormSheet(
    context,
    title: 'Edit token',
    initial: {
      'name': token.name,
      'dns': token.capabilities.contains('dns'),
      'tunnel': token.capabilities.contains('tunnel'),
      'automatic_dns': token.automaticDns,
      'proxied_dns': token.proxiedDns,
    },
    fields: [
      const FieldSpec('name', 'Name', required: true),
      const FieldSpec('token', 'New token', kind: FieldKind.secret, help: 'Leave empty to keep the current one.'),
      if (p != null) ..._metadataFields(p, editing: true),
      if (p == TokenProvider.cloudflare) ..._cloudflareFields,
    ],
    onSave: (v) async => repository.update(token.uuid, _body(v, p ?? TokenProvider.doppler, token: token)),
  );
  if (!ok || !context.mounted) return;
  ref.invalidate(integrationTokensProvider);
  ref.invalidate(integrationTokenProvider(token.uuid));
  toast(context, 'Saved', tone: Tone.success);
}
