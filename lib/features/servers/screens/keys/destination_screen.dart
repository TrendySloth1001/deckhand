import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/api/json.dart';
import '../../../../core/router.dart';
import '../../../../ui/ui.dart';
import '../../data/items.dart';
import '../../data/servers_repository.dart';
import '../../widgets/item_page.dart';

class DestinationScreen extends ConsumerWidget {
  const DestinationScreen(this.uuid, {super.key});
  final String uuid;

  ItemKey get _item => (ItemKind.destination, uuid);

  @override
  Widget build(BuildContext context, WidgetRef ref) => ItemPage(
    _item,
    deleteText: 'Move or delete the resources that use this network first.',
    builder: (d) {
      final server = d.str('server_uuid');
      final name = ref.watch(serversProvider).value?.where((s) => s.uuid == server).firstOrNull?.name;
      return [
        EditableSection(
          title: 'General',
          values: d,
          fields: [
            const FieldSpec('name', 'Name', required: true),
            const FieldSpec('network', 'Docker network', editable: false, copyable: true),
            FieldSpec(
              'type',
              'Type',
              editable: false,
              display: (v) => v == 'swarm' ? 'Docker Swarm (deprecated)' : 'Standalone Docker',
            ),
          ],
          onSave: (changes) => ref.updateItem(_item, changes),
        ),
        if (server != null)
          AppSection(
            padded: false,
            child: AppRow(
              title: name ?? 'Server',
              subtitle: const Text('Runs on this server'),
              leading: const RowIcon(LucideIcons.server),
              onTap: () => context.push(Routes.server(server)),
            ),
          ),
      ];
    },
  );
}
