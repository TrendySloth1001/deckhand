import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/api/json.dart';
import '../../../../core/router.dart';
import '../../../../ui/ui.dart';
import '../../data/server.dart';
import '../../data/servers_repository.dart';

/// Where a resource of this type is shown, and how the type is called.
(String route, String label, IconData icon) resourceLink(Json r) {
  final uuid = r.str('uuid') ?? '', type = r.str('type') ?? '';
  if (type == 'application') return (Routes.application(uuid), 'Application', LucideIcons.box);
  if (type == 'service') return (Routes.service(uuid), 'Service', LucideIcons.layers);
  final engine = type.replaceFirst('standalone-', '');
  const names = {
    'postgresql': 'PostgreSQL',
    'mysql': 'MySQL',
    'mariadb': 'MariaDB',
    'mongodb': 'MongoDB',
    'keydb': 'KeyDB',
  };
  final label = names[engine] ?? (engine.isEmpty ? 'Database' : engine[0].toUpperCase() + engine.substring(1));
  return (Routes.database(uuid), label, LucideIcons.database);
}

class ResourcesTab extends ConsumerStatefulWidget {
  const ResourcesTab(this.server, {super.key});
  final Server server;
  @override
  ConsumerState<ResourcesTab> createState() => _ResourcesTabState();
}

class _ResourcesTabState extends ConsumerState<ResourcesTab> {
  String _query = '';

  @override
  Widget build(BuildContext context) => AsyncView(
    value: ref.watch(serverResourcesProvider(widget.server.uuid)),
    onRetry: () => ref.invalidate(serverResourcesProvider(widget.server.uuid)),
    isEmpty: (list) => list.isEmpty,
    empty: const EmptyState(
      icon: LucideIcons.box,
      title: 'Nothing runs here yet',
      text: 'Choose this server when you create an application, database or service.',
    ),
    data: (list) {
      final shown = [
        for (final r in list)
          if ((r.str('name') ?? '').toLowerCase().contains(_query.toLowerCase())) r,
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (list.length > 5)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SearchField(hint: 'Search resources', onChanged: (v) => setState(() => _query = v)),
            ),
          if (shown.isEmpty)
            const EmptyState(icon: LucideIcons.searchX, title: 'No matching resources')
          else
            AppSection(padded: false, child: AppRows(children: [for (final r in shown) _row(context, r)])),
        ],
      );
    },
  );

  Widget _row(BuildContext context, Json r) {
    final (route, label, icon) = resourceLink(r);
    return AppRow(
      title: r.str('name') ?? label,
      subtitle: Text(label),
      leading: RowIcon(icon),
      trailing: StatusBadge(ResourceStatus.parse(r.str('status')), small: true),
      onTap: () => context.push(route),
    );
  }
}
