import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../ui/ui.dart';
import '../../data/items.dart';
import '../../data/server.dart';
import '../../widgets/destinations.dart';

class DestinationsTab extends ConsumerWidget {
  const DestinationsTab(this.server, {super.key});
  final Server server;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final add = AppButton(
      'Add',
      icon: LucideIcons.plus,
      onPressed: () => createDestination(context, ref, server: server),
    );
    return AsyncView(
      value: ref.watch(serverDestinationsProvider(server.uuid)),
      onRetry: () => ref.invalidate(serverDestinationsProvider(server.uuid)),
      data: (list) => AppSection(
        title: 'Destinations',
        subtitle: 'Docker networks that resources on this server join',
        actions: [add],
        padded: false,
        child: list.isEmpty
            ? const EmptyState(
                icon: LucideIcons.network,
                title: 'No destinations yet',
                text: 'Resources need a Docker network to run in.',
              )
            : AppRows(children: [for (final d in list) DestinationRow(d)]),
      ),
    );
  }
}
