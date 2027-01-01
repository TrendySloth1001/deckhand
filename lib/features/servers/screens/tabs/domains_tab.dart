import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/api/json.dart';
import '../../../../ui/ui.dart';
import '../../data/server.dart';
import '../../data/servers_repository.dart';
import '../../widgets/common.dart';

class DomainsTab extends ConsumerWidget {
  const DomainsTab(this.server, {super.key});
  final Server server;

  static List<String> _of(Json group) => {for (final d in group['domains'] as List? ?? const []) '$d'}.toList()..sort();

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncView(
    value: ref.watch(serverDomainsProvider(server.uuid)),
    onRetry: () => ref.invalidate(serverDomainsProvider(server.uuid)),
    isEmpty: (groups) => groups.every((g) => _of(g).isEmpty),
    empty: const EmptyState(
      icon: LucideIcons.globe,
      title: 'No domains yet',
      text: 'The domains of applications and services on this server appear here.',
    ),
    data: (groups) => SectionStack([
      for (final g in groups)
        if (_of(g).isNotEmpty)
          AppSection(
            title: g.str('ip') ?? 'Domains',
            subtitle: 'These domains should point to this address.',
            padded: false,
            child: AppRows(
              children: [
                for (final d in _of(g))
                  AppRow(
                    title: d,
                    chevron: false,
                    trailing: AppIconButton(
                      LucideIcons.copy,
                      label: 'Copy $d',
                      size: 15,
                      onPressed: () => copyText(context, d, what: 'Domain copied'),
                    ),
                    onTap: () => openLink(context, 'https://$d'),
                  ),
              ],
            ),
          ),
    ]),
  );
}
