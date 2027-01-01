import 'package:flutter/material.dart';

import '../../../ui/ui.dart';
import '../data/application.dart';

/// Domains of a Docker Compose application, which belong to its services.
/// [onSave] gets every service, because Coolify replaces the whole list.
class ComposeDomainsSection extends StatelessWidget {
  const ComposeDomainsSection({super.key, required this.services, required this.onSave});
  final List<ComposeService> services;
  final Future<void> Function(List<Json> all) onSave;

  Future<void> _edit(BuildContext context, ComposeService s) async {
    final ok = await showFormSheet(
      context,
      title: s.name,
      initial: {'docker_compose_domains': s.domains.join('\n'), 'redirect': s.redirect ?? 'both'},
      fields: const [
        FieldSpec(
          'docker_compose_domains',
          'Domains',
          kind: FieldKind.multiline,
          hint: 'https://app.example.com',
          help: 'One per line. Add a port, as in https://app.example.com:3000, if the service listens on another one.',
        ),
        FieldSpec('redirect', 'www redirect', kind: FieldKind.select, options: redirectOptions),
      ],
      changesOnly: false,
      onSave: (v) => onSave([
        for (final x in services)
          if (x.name == s.name)
            {
              'name': x.name,
              'domain': splitDomains(v['docker_compose_domains'] as String?).join(','),
              'redirect': v['redirect'],
            }
          else
            {'name': x.name, 'domain': x.domains.join(','), 'redirect': ?x.redirect},
      ]),
    );
    if (ok && context.mounted) toast(context, 'Saved', tone: Tone.success);
  }

  @override
  Widget build(BuildContext context) => AppSection(
    title: 'Domains',
    subtitle: 'Each service has its own.',
    padded: false,
    child: services.isEmpty
        ? const EmptyState(
            icon: LucideIcons.globe,
            title: 'No services to show',
            text: "Either the Compose file isn't loaded yet, or your token can't read it.",
          )
        : AppRows(
            children: [
              for (final s in services)
                AppRow(
                  title: s.name,
                  subtitle: Text(s.domains.isEmpty ? 'No domain' : s.domains.join('\n')),
                  onTap: () => _edit(context, s),
                ),
            ],
          ),
  );
}

const redirectOptions = <Option<Object>>[
  Option('both', 'No redirect'),
  Option('www', 'Redirect to www'),
  Option('non-www', 'Redirect to non-www'),
];
