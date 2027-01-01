import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../ui/ui.dart';
import '../../data/application.dart';
import '../../data/save.dart';
import '../../widgets/compose_domains.dart';
import '../../widgets/links.dart';
import '../../widgets/settings_card.dart';

List<Widget> domainSettings(AppInfo app) => [
  if (app.labelsByHand)
    const Callout(
      'The labels of this application are managed by hand. Domains, redirects and passwords only work if you also put them in the labels.',
      title: 'Labels are managed by hand',
      tone: Tone.warning,
    ),
  DomainsSection(app),
  SettingsCard(
    app,
    title: 'Redirects',
    subtitle: 'For all domains of this application.',
    fields: [
      if (!app.isCompose)
        const FieldSpec(
          'redirect',
          'www redirect',
          kind: FieldKind.select,
          options: redirectOptions,
          emptyText: 'No redirect',
        ),
      const FieldSpec(
        'is_force_https_enabled',
        'Redirect HTTP to HTTPS',
        kind: FieldKind.toggle,
        help: 'Turn it off only when a Cloudflare Tunnel or another proxy reaches Coolify over HTTP.',
      ),
      choice(
        'is_permanent_redirect_enabled',
        'Redirect type',
        on: 'Permanent',
        off: 'Temporary',
        help: 'Browsers remember a permanent redirect. Use temporary while you test.',
      ),
    ],
  ),
  if (!app.isCompose) _basicAuth(app),
];

Widget _basicAuth(AppInfo app) {
  bool on(Map<String, Object?> v) => v['is_http_basic_auth_enabled'] == true;
  bool argon(Map<String, Object?> v) => on(v) && v['http_basic_auth_hash_algorithm'] == 'argon2id';
  return SettingsCard(
    app,
    title: 'HTTP basic authentication',
    subtitle: 'Asks every visitor for a name and password.',
    fields: [
      const FieldSpec('is_http_basic_auth_enabled', 'Ask for a password', kind: FieldKind.toggle),
      FieldSpec('http_basic_auth_username', 'Username', required: true, visibleWhen: on),
      FieldSpec(
        'http_basic_auth_password',
        'Password',
        kind: FieldKind.secret,
        required: true,
        visibleWhen: on,
        validate: (v) => '${v ?? ''}'.length > 72 ? 'Use at most 72 characters.' : null,
      ),
      FieldSpec(
        'http_basic_auth_hash_algorithm',
        'Password hashing',
        kind: FieldKind.select,
        visibleWhen: on,
        help: 'Argon2id needs the Caddy proxy, version 2.11 or newer.',
        options: const [Option('bcrypt', 'bcrypt'), Option('argon2id', 'Argon2id')],
      ),
      FieldSpec(
        'http_basic_auth_bcrypt_cost',
        'Cost factor',
        kind: FieldKind.select,
        visibleWhen: (v) => on(v) && !argon(v),
        help: 'Each step doubles the work to check or crack the password.',
        options: [for (var i = 4; i <= 14; i++) Option(i, '$i')],
      ),
      FieldSpec(
        'http_basic_auth_argon2id_memory_cost',
        'Memory',
        kind: FieldKind.select,
        visibleWhen: argon,
        options: [
          for (final m in const [8, 16, 32, 64, 128, 256]) Option(m * 1024, '$m MiB'),
        ],
      ),
      FieldSpec(
        'http_basic_auth_argon2id_time_cost',
        'Iterations',
        kind: FieldKind.select,
        visibleWhen: argon,
        options: [for (var i = 1; i <= 12; i++) Option(i, '$i')],
      ),
    ],
  );
}

/// The list of domains. Each can be opened, changed and removed.
class DomainsSection extends ConsumerWidget {
  const DomainsSection(this.app, {super.key});
  final AppInfo app;

  Future<void> _form(BuildContext context, WidgetRef ref, {String? old}) async {
    final saved = await showFormSheet(
      context,
      title: old == null ? 'Add domain' : 'Edit domain',
      saveLabel: old == null ? 'Add' : 'Save',
      changesOnly: false,
      initial: {'domains': old == null ? 'https://' : app.withPort(old), 'noindex': app.noindexDomains.contains(old)},
      fields: [
        FieldSpec(
          'domains',
          'Domain',
          required: true,
          hint: 'https://app.example.com',
          help: 'Add a port, as in https://app.example.com:3000, if this domain goes to another port.',
          validate: _check,
        ),
        const FieldSpec('noindex', 'Hide from search engines', kind: FieldKind.toggle),
      ],
      onSave: (v) {
        final url = '${v['domains']}'.trim();
        final others = [
          for (final d in app.domains)
            if (d != old) d,
        ];
        return saveApplication(context, ref, app.uuid, {
          // Nothing new to ask about when the address stays the same.
          if (old != null && url == app.withPort(old)) 'force_domain_override': true,
          'domains': old == null
              ? [...others.map(app.withPort), url].join(',')
              : [for (final d in app.domains) d == old ? url : app.withPort(d)].join(','),
          'noindex_domains': [
            ...app.noindexDomains.where(others.contains),
            if (v['noindex'] == true) _withoutPort(url),
          ],
        });
      },
    );
    if (saved && context.mounted) toast(context, 'Saved', tone: Tone.success);
  }

  static String? _check(Object? v) {
    final uri = Uri.tryParse('$v');
    if (!isWebLink('$v') || uri == null || uri.host.isEmpty) return 'Start with https:// or http://';
    return '$v'.contains(',') ? 'Add one domain at a time.' : null;
  }

  static String _withoutPort(String url) {
    final uri = Uri.parse(url);
    return uri.hasPort ? url.replaceFirst(':${uri.port}', '') : url;
  }

  Future<void> _remove(BuildContext context, WidgetRef ref, String domain) async {
    final ok = await confirmAction(
      context,
      title: 'Remove this domain?',
      text: '$domain stops working after the next deployment. A DNS record that Coolify made for it is deleted too.',
      button: 'Remove',
      danger: true,
    );
    if (ok == null || !context.mounted) return;
    await runAction(
      context,
      () => saveApplication(context, ref, app.uuid, {
        // The domains that stay were accepted before, so Coolify should not ask about them again.
        'force_domain_override': true,
        'domains': [
          for (final d in app.domains)
            if (d != domain) app.withPort(d),
        ].join(','),
      }),
      done: 'Domain removed',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (app.isCompose) {
      return ComposeDomainsSection(
        services: app.composeServices,
        onSave: (all) => saveApplication(context, ref, app.uuid, {'docker_compose_domains': all}),
      );
    }
    return AppSection(
      title: 'Domains',
      padded: false,
      actions: [AppButton('Add', icon: LucideIcons.plus, onPressed: () => _form(context, ref))],
      child: app.domains.isEmpty
          ? const EmptyState(icon: LucideIcons.globe, title: 'No domains', text: 'Press Add to give it an address.')
          : AppRows(
              children: [
                for (final d in app.domains)
                  AppRow(
                    title: d,
                    subtitle: Text(
                      [
                        'Port ${app.portOf(d) ?? app.json.str('ports_exposes')?.split(',').first ?? 'missing'}',
                        if (app.noindexDomains.contains(d)) 'hidden from search engines',
                      ].join(', '),
                    ),
                    onTap: () => showActions(
                      context,
                      title: d,
                      actions: [
                        SheetAction('Open', LucideIcons.externalLink, () => openLink(context, d)),
                        SheetAction('Copy', LucideIcons.copy, () => copyText(context, d, what: 'Domain copied')),
                        SheetAction('Edit', LucideIcons.pencil, () => _form(context, ref, old: d)),
                        SheetAction('Remove', LucideIcons.trash2, () => _remove(context, ref, d), danger: true),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
