import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../core/ssh/ssh.dart';
import '../../../ui/ui.dart';
import '../data/overview.dart';
import 'status_row.dart';

class ServerRow extends ConsumerWidget {
  const ServerRow(this.server, {super.key});
  final ServerSummary server;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ready = server.ok && (ref.watch(sshReadyProvider(server.uuid)).value ?? false);
    final text = server.description ?? server.ip;
    return StatusRow(
      title: server.name,
      leading: const RowIcon(LucideIcons.server),
      subtitle: text == null && !ready
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (text != null) Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
                if (ready) _Usage(server.uuid),
              ],
            ),
      status: StatusBadge(server.status, small: true),
      onTap: () => context.push(Routes.server(server.uuid)),
    );
  }
}

class _Usage extends ConsumerWidget {
  const _Usage(this.serverUuid);
  final String serverUuid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usage = ref.watch(usageProvider(serverUuid));
    final now = usage.value?.latest;
    if (now == null) return Text(usage.hasError ? errorText(usage.error!) : 'Reading live usage…');
    double? share(int? used, int? total) => used == null || total == null || total == 0 ? null : used / total * 100;
    final memory = share(now.memUsed, now.memTotal), disk = share(now.diskUsed, now.diskTotal);
    final bars = [
      UsageBar(label: 'CPU', percent: now.cpuPercent, text: percent(now.cpuPercent)),
      UsageBar(label: 'Memory', percent: memory, text: percent(memory)),
      UsageBar(label: 'Disk', percent: disk, text: percent(disk)),
    ];
    final large = MediaQuery.textScalerOf(context).scale(10) > 13;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: large
          ? Column(spacing: 6, children: bars)
          : Row(spacing: 12, children: [for (final b in bars) Expanded(child: b)]),
    );
  }
}
