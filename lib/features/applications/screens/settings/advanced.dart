import 'package:flutter/material.dart';

import '../../../../ui/ui.dart';
import '../../data/application.dart';
import '../../widgets/settings_card.dart';

List<Widget> advancedSettings(AppInfo app) => [
  if (!app.isImage)
    SettingsCard(
      app,
      title: 'Build & deploy',
      fields: [
        choice(
          'disable_build_cache',
          'Build cache',
          on: 'Rebuild from scratch every time',
          off: 'Use Docker build cache',
        ),
        choice(
          'inject_build_args_to_dockerfile',
          'Build arguments',
          on: 'Inject build args automatically',
          off: 'Managed manually in Dockerfile',
        ),
        const FieldSpec(
          'use_build_secrets',
          'Build secrets',
          kind: FieldKind.toggle,
          help: 'Passes build-time variables as Docker build secrets, so they do not end up in the image.',
        ),
        choice(
          'include_source_commit_in_build',
          'Source commit availability',
          on: 'Available during build',
          off: 'Runtime only (preserves cache)',
          help: 'SOURCE_COMMIT during the build makes the cache useless after each commit.',
        ),
        choice(
          'include_network_hosts_in_build',
          'Network hosts during build',
          on: 'Add network containers as hosts',
          off: 'Do not add (preserves cache)',
          help: 'Lets the build reach other containers on the network by name.',
        ),
      ],
    ),
  if (app.isCompose)
    SettingsCard(
      app,
      title: 'Docker Compose',
      fields: [
        choice(
          'is_raw_compose_deployment_enabled',
          'Compose deployment',
          on: 'Raw (deploy file as-is)',
          off: 'Managed by Coolify',
          help: 'In raw mode you set up the proxy yourself.',
        ),
        choice(
          'connect_to_docker_network',
          'Predefined network',
          on: 'Connect to the predefined Coolify network',
          off: 'Use the stack network only',
          help: 'Needed to reach other resources on the server by name.',
        ),
      ],
    ),
  SettingsCard(
    app,
    title: 'Environment variables',
    fields: const [
      FieldSpec('is_env_sorting_enabled', 'Sort by name', kind: FieldKind.toggle),
      FieldSpec(
        'include_coolify_default_variables',
        'Add COOLIFY_* variables',
        kind: FieldKind.toggle,
        help: 'Such as COOLIFY_URL and COOLIFY_FQDN.',
      ),
      FieldSpec(
        'redact_all_env_values_in_logs',
        'Hide all values in logs',
        kind: FieldKind.toggle,
        help: 'When off, only locked variables are hidden.',
      ),
    ],
  ),
  if (app.labelsByHand)
    const AppSection(
      title: 'Proxy',
      child: Text('The labels are managed by hand, so the proxy is set up there. See Container, Labels.'),
    )
  else
    SettingsCard(
      app,
      title: 'Proxy',
      fields: [
        const FieldSpec('is_gzip_enabled', 'Gzip compression', kind: FieldKind.toggle),
        choice(
          'is_stripprefix_enabled',
          'Path prefixes',
          on: 'Strip prefixes',
          off: 'Keep paths as-is',
          help: 'Strips the path of the domain, such as /api, before the request reaches the application.',
        ),
        const FieldSpec(
          'traefik_certificate_resolver',
          'Certificate resolver',
          emptyText: 'Server setting',
          help: 'For Traefik. Empty uses the setting of the server, and none uses your own certificates.',
        ),
      ],
    ),
];
