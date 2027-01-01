import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../core/ssh/ssh.dart';
import '../../../ui/ui.dart';
import '../data/overview.dart';
import 'status_row.dart';

/// A server with its state, and under it how busy it is once SSH is set up.
class ServerRow extends ConsumerWidget {
  const ServerRow(this.server, {super.key});
  final ServerSummary server;

  /// Coolify describes its own server with a long warning. Here a few words do.
  String? get _about => switch (server.description) {
    final d? when d.startsWith('This is the server where Coolify is running') => 'Runs Coolify',
    final d => d ?? server.ip,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ready = server.ok && (ref.watch(sshReadyProvider(server.uuid)).value ?? false);
    final usage = ready ? ref.watch(usageProvider(server.uuid)) : null;
    final up = usage?.value?.latest?.uptime;
    final text = [?_about, if (up != null) 'up ${_days(up)}'].join(' · ');
    void open() => context.push(Routes.server(server.uuid));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        StatusRow(
          title: server.name,
          leading: const RowIcon(LucideIcons.server),
          subtitle: text.isEmpty ? null : Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
          status: StatusBadge(server.status, small: true),
          onTap: open,
        ),
        if (usage != null) InkWell(onTap: open, child: _Usage(usage)),
      ],
    );
  }

  static String _days(Duration d) => d.inDays > 0
      ? count(d.inDays, 'day')
      : d.inHours > 0
      ? count(d.inHours, 'hour')
      : count(d.inMinutes, 'minute');
}

class _Usage extends StatelessWidget {
  const _Usage(this.usage);
  final AsyncValue<UsageHistory> usage;

  static double? _share(int? used, int? total) =>
      used == null || total == null || total == 0 ? null : used / total * 100;

  /// Both in the unit of the total: 28 of 62 GB.
  static String? _amount(int? used, int? total) {
    if (used == null || total == null || total == 0) return null;
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    var unit = 0;
    num size = 1;
    while (total / size >= 1024 && unit < units.length - 1) {
      size *= 1024;
      unit++;
    }
    String figure(int n) => (n / size).toStringAsFixed(total / size >= 10 || unit == 0 ? 0 : 1);
    return '${figure(used)} of ${figure(total)} ${units[unit]}';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, now = usage.value?.latest;
    if (now == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
        child: Text(usage.hasError ? errorText(usage.error!) : 'Reading live usage…', style: context.t.caption),
      );
    }
    final load = now.load1;
    final parts = [
      _Meter(LucideIcons.cpu, 'CPU', now.cpuPercent, load == null ? null : 'Load ${load.toStringAsFixed(2)}'),
      _Meter(LucideIcons.memoryStick, 'Memory', _share(now.memUsed, now.memTotal), _amount(now.memUsed, now.memTotal)),
      _Meter(LucideIcons.hardDrive, 'Disk', _share(now.diskUsed, now.diskTotal), _amount(now.diskUsed, now.diskTotal)),
    ];
    final line = BorderSide(color: c.cardBorder);
    return Container(
      decoration: BoxDecoration(border: Border(top: line)),
      child: context.largeText
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: parts)
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, p) in parts.indexed)
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(border: i == 0 ? null : Border(left: line)),
                        child: p,
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

/// One large figure, how full that is, and the amount behind it.
class _Meter extends StatelessWidget {
  const _Meter(this.icon, this.label, this.share, this.amount);
  final IconData icon;
  final String label;
  final double? share;
  final String? amount;

  @override
  Widget build(BuildContext context) {
    final c = context.c, figure = percent(share);
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: '$label, $figure${amount == null ? '' : ', $amount'}',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 13, color: c.fgFaint),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.t.caption),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              figure,
              style: context.t.page.copyWith(
                fontSize: 21,
                height: 1.2,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                minHeight: 4,
                value: ((share ?? 0) / 100).clamp(0, 1),
                backgroundColor: c.selected,
                color: usageTone(share).of(c),
              ),
            ),
            if (amount != null) ...[
              const SizedBox(height: 7),
              Text(amount!, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.t.caption),
            ],
          ],
        ),
      ),
    );
  }
}
