import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/session.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';

typedef _Link = ({String title, IconData icon, String route});

/// Everything that has no tab of its own, in the order of the website's sidebar.
final _groups = <(String, List<_Link>)>[
  (
    'Monitoring',
    [
      (title: 'Ask', icon: LucideIcons.sparkles, route: Routes.settings('ask')),
      (title: 'Vulnerabilities', icon: LucideIcons.shieldAlert, route: Routes.vulnerabilities),
      (title: 'Terminal', icon: LucideIcons.squareTerminal, route: Routes.terminal),
    ],
  ),
  (
    'Integrations',
    [
      (title: 'Git sources', icon: LucideIcons.gitBranch, route: Routes.settings('sources')),
      (title: 'Destinations', icon: LucideIcons.network, route: Routes.settings('destinations')),
      (title: 'Backup storage', icon: LucideIcons.hardDrive, route: Routes.settings('storages')),
      (title: 'DNS', icon: LucideIcons.globe, route: Routes.settings('dns')),
      (title: 'Secret managers', icon: LucideIcons.vault, route: Routes.settings('secret-managers')),
    ],
  ),
  (
    'Shared',
    [
      (title: 'Shared variables', icon: LucideIcons.variable, route: Routes.settings('shared-variables')),
      (title: 'Tags', icon: LucideIcons.tags, route: Routes.settings('tags')),
    ],
  ),
  (
    'Team',
    [
      (title: 'Team and members', icon: LucideIcons.users, route: Routes.settings('team')),
      (title: 'Audit log', icon: LucideIcons.history, route: Routes.audit),
      (title: 'Notifications', icon: LucideIcons.bell, route: Routes.settings('notifications')),
    ],
  ),
  (
    'Keys & Tokens',
    [
      (title: 'Private keys', icon: LucideIcons.keyRound, route: Routes.settings('private-keys')),
      (title: 'Cloud tokens', icon: LucideIcons.cloud, route: Routes.settings('cloud-tokens')),
      (title: 'Integration tokens', icon: LucideIcons.link, route: Routes.settings('integration-tokens')),
      (title: 'Cloud-init scripts', icon: LucideIcons.fileCode, route: Routes.settings('cloud-init')),
    ],
  ),
  (
    'Instance settings',
    [
      (title: 'Email', icon: LucideIcons.mail, route: Routes.settings('email')),
      (title: 'API and MCP', icon: LucideIcons.plug, route: Routes.settings('instance')),
    ],
  ),
  (
    'This app',
    [
      (title: 'Appearance', icon: LucideIcons.palette, route: Routes.settings('appearance')),
      (title: 'Connections', icon: LucideIcons.arrowLeftRight, route: Routes.settings('connections')),
      (title: 'About', icon: LucideIcons.info, route: Routes.settings('about')),
    ],
  ),
];

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(sessionProvider).value?.active;
    return AppPage(
      title: 'More',
      children: [
        if (active != null)
          AppSection(
            padded: false,
            child: AppRow(
              leading: const RowIcon(LucideIcons.server),
              title: active.name,
              subtitle: Text(
                [
                  active.baseUrl,
                  [?active.teamName, if (active.version != null) 'Coolify ${active.version}'].join(' · '),
                ].where((line) => line.isNotEmpty).join('\n'),
              ),
              onTap: () => context.push(Routes.settings('connections')),
            ),
          ),
        AppGrid(
          minWidth: 320,
          children: [
            for (final (title, links) in _groups)
              AppSection(
                title: title,
                padded: false,
                child: AppRows(
                  children: [
                    for (final l in links)
                      AppRow(leading: RowIcon(l.icon), title: l.title, onTap: () => context.push(l.route)),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
