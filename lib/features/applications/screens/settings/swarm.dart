import 'package:flutter/material.dart';

import '../../../../ui/ui.dart';
import '../../data/application.dart';

/// Coolify's API sends these settings but doesn't take them.
List<Widget> swarmSettings(AppInfo app) => [
  const Callout('Docker Swarm is deprecated in Coolify. These settings can only be changed on the website.'),
  EditableSection(
    title: 'Swarm configuration',
    values: app.values,
    fields: const [
      FieldSpec('swarm_replicas', 'Replicas', editable: false),
      FieldSpec(
        'is_swarm_only_worker_nodes',
        'Node placement',
        kind: FieldKind.select,
        editable: false,
        options: [Option(true, 'Worker nodes only'), Option(false, 'Manager and worker nodes')],
      ),
      FieldSpec('swarm_placement_constraints', 'Custom placement constraints', kind: FieldKind.code, editable: false),
    ],
  ),
];
