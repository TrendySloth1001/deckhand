import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../ui/ui.dart';
import '../../data/application.dart';
import '../../data/repository.dart';
import '../../routes.dart';

class SettingsPage {
  const SettingsPage(this.id, this.title, this.about, this.icon);
  final String id, title, about;
  final IconData icon;
}

/// The website's settings pages that this application has, in the website's order.
List<SettingsPage> settingsPagesFor(AppInfo app, {required bool swarm}) => [
  const SettingsPage('general', 'General', 'Name, ports and network names', LucideIcons.settings),
  SettingsPage(
    'domains',
    'Domains',
    app.isCompose ? 'Addresses and redirects' : 'Addresses, redirects and password',
    LucideIcons.globe,
  ),
  const SettingsPage('build', 'Build & deploy', 'Build type, image and commands', LucideIcons.hammer),
  if (app.isGit)
    const SettingsPage('source', 'Git source', 'Repository, branch and auto deploy', LucideIcons.gitBranch),
  const SettingsPage('container', 'Container', 'Name, Docker options and labels', LucideIcons.box),
  if (!app.isCompose) const SettingsPage('health', 'Health check', 'When it counts as ready', LucideIcons.heartPulse),
  if (!app.isCompose) const SettingsPage('limits', 'Resource limits', 'CPU and memory', LucideIcons.cpu),
  const SettingsPage('advanced', 'Advanced', 'Build cache, variables and proxy', LucideIcons.slidersHorizontal),
  const SettingsPage('webhooks', 'Webhooks', 'Deploy from another service', LucideIcons.webhook),
  if (swarm) const SettingsPage('swarm', 'Swarm', 'Replicas and placement', LucideIcons.network),
];

bool onSwarm(WidgetRef ref, AppInfo app) =>
    ref.watch(appServersProvider(app.uuid)).value?.any((s) => s.primary && s.swarm) ?? false;

class SettingsIndex extends ConsumerWidget {
  const SettingsIndex(this.app, {super.key});
  final AppInfo app;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (app.secretsHidden) ...[
        const Callout(
          "Your token can't read secrets, so commands, labels and webhook secrets are hidden. Use a token with read:sensitive to see them.",
        ),
        const SizedBox(height: Gap.m),
      ],
      AppSection(
        title: 'Settings',
        padded: false,
        child: AppRows(
          children: [
            for (final p in settingsPagesFor(app, swarm: onSwarm(ref, app)))
              AppRow(
                leading: RowIcon(p.icon),
                title: p.title,
                subtitle: Text(p.about),
                onTap: () => context.push(applicationSettingsRoute(app.uuid, p.id)),
              ),
          ],
        ),
      ),
    ],
  );
}
