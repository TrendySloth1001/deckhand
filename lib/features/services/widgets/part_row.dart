import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../ui/ui.dart';
import '../data/service.dart';

/// A part of the service in a list, with its own status.
class PartRow extends StatelessWidget {
  const PartRow(this.part, {super.key});
  final ServicePart part;

  @override
  Widget build(BuildContext context) => AppRow(
    leading: RowIcon(part.isDatabase ? LucideIcons.database : LucideIcons.box),
    title: part.name,
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(part.image ?? 'Built from the compose file', maxLines: 2, overflow: TextOverflow.ellipsis),
        if (part.excluded) const Text('Not counted in the service status'),
        if (part.hitRestartLimit) const Text('Stopped after too many restarts'),
      ],
    ),
    trailing: StatusBadge(part.status, small: true),
    onTap: () => context.push(part.key.route),
  );
}
