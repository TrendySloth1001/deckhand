import 'package:flutter/material.dart';

import '../../../../ui/ui.dart';
import '../../data/application.dart';
import '../../widgets/settings_card.dart';

List<Widget> generalSettings(AppInfo app) => [
  SettingsCard(
    app,
    title: 'Application details',
    fields: const [
      FieldSpec('name', 'Name', required: true),
      FieldSpec('description', 'Description'),
      FieldSpec('uuid', 'UUID', editable: false, copyable: true),
    ],
  ),
  if (!app.isCompose) ...[
    if (app.json.str('ports_exposes') == null && app.domains.isNotEmpty)
      const Callout(
        'It has a domain, but no exposed port, so the proxy can\'t reach it. That is normal for workers and bots.',
        title: 'No ports exposed',
      ),
    SettingsCard(
      app,
      title: 'Networking',
      fields: [
        FieldSpec(
          'ports_exposes',
          'Ports exposes',
          hint: '3000,3001',
          // A static site is served by Nginx, which always listens on 80.
          editable: !app.isStatic,
          emptyText: 'None',
          help: 'The ports your application listens on, separated by commas. The first one is used for health checks.',
        ),
        const FieldSpec(
          'ports_mappings',
          'Port mappings',
          hint: '3000:3000',
          emptyText: 'None',
          help: 'Opens ports on the server itself, as host:container. Rolling updates then stop working.',
        ),
        const FieldSpec(
          'custom_network_aliases',
          'Network aliases',
          hint: 'api.internal,api.local',
          emptyText: 'None',
          help: 'Extra names for the container inside the Docker network, separated by commas.',
        ),
      ],
    ),
  ],
];
