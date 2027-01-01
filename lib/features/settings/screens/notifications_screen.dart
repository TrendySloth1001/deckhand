import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../ui/ui.dart';
import '../data/notifications.dart';

/// Every channel, and whether it is on.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppPage(
    title: 'Notifications',
    narrow: true,
    onRefresh: () => ref.refresh(channelsProvider.future),
    children: [
      Text('Where Coolify tells your team about deployments, backups and servers.', style: context.t.dim),
      AsyncView(
        value: ref.watch(channelsProvider),
        loading: const SkeletonList(rows: 6),
        onRetry: () => ref.invalidate(channelsProvider),
        data: (channels) => AppSection(
          padded: false,
          child: AppRows(
            children: [
              for (final s in channels)
                AppRow(
                  leading: RowIcon(s.channel.icon),
                  title: s.channel.label,
                  subtitle: Text('${s.knownEvents.where(s.isOn).length} of ${s.knownEvents.length} events'),
                  trailing: StatusBadge.text(s.statusText, s.enabled ? Tone.success : Tone.neutral),
                  onTap: () => context.push(s.channel.route),
                ),
            ],
          ),
        ),
      ),
    ],
  );
}
