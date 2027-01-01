import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/json.dart';
import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/items.dart';
import '../widgets/create_items.dart';
import '../widgets/destinations.dart';

/// The lists under More: private keys, cloud tokens, cloud-init scripts and destinations.
class ItemsScreen extends ConsumerWidget {
  const ItemsScreen(this.kind, {super.key});
  final ItemKind kind;

  ({String title, String about, IconData icon, String empty}) get _words => switch (kind) {
    ItemKind.key => (
      title: 'Private keys',
      about: 'SSH keys for servers and private repositories.',
      icon: LucideIcons.keyRound,
      empty: 'Add or generate a key to connect servers and private repositories.',
    ),
    ItemKind.cloudToken => (
      title: 'Cloud tokens',
      about: 'API tokens of providers that Coolify can create servers at.',
      icon: LucideIcons.cloud,
      empty: 'Add a provider token to create servers from here.',
    ),
    ItemKind.cloudInit => (
      title: 'Cloud-init scripts',
      about: 'Scripts that run the first time a new cloud server starts.',
      icon: LucideIcons.fileCode,
      empty: 'Save a script to use it again for new servers.',
    ),
    ItemKind.destination => (
      title: 'Destinations',
      about: 'Docker networks that your resources join.',
      icon: LucideIcons.network,
      empty: 'Add a Docker network to choose where resources run.',
    ),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final w = _words, items = ref.watch(itemsProvider(kind));
    return AppPage(
      title: w.title,
      narrow: true,
      actions: [
        AppIconButton(LucideIcons.plus, label: 'New ${kind.noun}', onPressed: () => createNewItem(context, ref, kind)),
      ],
      onRefresh: () => ref.refresh(itemsProvider(kind).future),
      children: [
        Text(w.about, style: context.t.dim),
        AsyncView(
          value: items,
          onRetry: () => ref.invalidate(itemsProvider(kind)),
          isEmpty: (list) => list.isEmpty,
          empty: EmptyState(
            icon: w.icon,
            title: 'No ${w.title.toLowerCase()} yet',
            text: w.empty,
            action: AppButton(
              'New ${kind.noun}',
              icon: LucideIcons.plus,
              kind: ButtonKind.primary,
              onPressed: () => createNewItem(context, ref, kind),
            ),
          ),
          data: (list) => AppSection(
            padded: false,
            child: AppRows(
              children: [
                for (final i in list)
                  if (kind == ItemKind.destination) DestinationRow(i, showServer: true) else _row(context, i, w.icon),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, Json i, IconData icon) {
    final weak = kind == ItemKind.key && i.boolean('is_weak') == true;
    final about = switch (kind) {
      ItemKind.key => [keyTypeLabel(i), ?i.str('description')].join(' · '),
      ItemKind.cloudToken => [
        providerLabel(i.str('provider')),
        if (i.integer('servers_count') != null) count(i.integer('servers_count')!, 'server'),
      ].join(' · '),
      _ => 'Changed ${timeAgo(i.date('updated_at'))}',
    };
    return AppRow(
      title: i.str('name') ?? kind.noun,
      subtitle: Text(about, maxLines: 2, overflow: TextOverflow.ellipsis),
      leading: RowIcon(icon),
      trailing: weak ? StatusBadge.text('Weak', Tone.warning, small: true) : null,
      onTap: () => context.push('${Routes.settings(_section)}/${i.str('uuid')}'),
    );
  }

  String get _section => switch (kind) {
    ItemKind.key => 'private-keys',
    ItemKind.cloudToken => 'cloud-tokens',
    ItemKind.cloudInit => 'cloud-init',
    ItemKind.destination => 'destinations',
  };
}
