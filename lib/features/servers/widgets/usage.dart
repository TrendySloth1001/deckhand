import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../core/ssh/ssh.dart';
import '../../../ui/ui.dart';

double? _share(int? used, int? total) => used == null || total == null || total == 0 ? null : used * 100 / total;

/// One line of live usage, for a list.
class UsageLine extends ConsumerWidget {
  const UsageLine(this.uuid, {super.key});
  final String uuid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usage = ref.watch(usageProvider(uuid));
    final u = usage.value?.latest;
    final text = u != null
        ? 'CPU ${percent(u.cpuPercent)} · Memory ${percent(_share(u.memUsed, u.memTotal))} · Disk ${percent(_share(u.diskUsed, u.diskTotal))}'
        : usage.hasError
        ? 'Live usage is not available'
        : 'Reading usage…';
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(text, style: context.t.caption),
    );
  }
}

/// Live usage over SSH, or an offer to set SSH up.
class UsageSection extends ConsumerWidget {
  const UsageSection(this.uuid, {super.key});
  final String uuid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ready = ref.watch(sshReadyProvider(uuid));
    return AppSection(
      title: 'Live usage',
      child: AsyncView(
        value: ready,
        onRetry: () => ref.invalidate(sshReadyProvider(uuid)),
        loading: const SkeletonList(rows: 2),
        data: (on) => on ? _Live(uuid) : _SetUp(uuid),
      ),
    );
  }
}

class _SetUp extends StatelessWidget {
  const _SetUp(this.uuid);
  final String uuid;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'CPU, memory and disk are read over SSH, straight from this phone. Set up SSH for this server to see them.',
        style: context.t.dim,
      ),
      const SizedBox(height: 6),
      AppButton('Set up SSH', icon: LucideIcons.terminal, onPressed: () => context.push(Routes.shell(uuid))),
    ],
  );
}

class _Live extends ConsumerWidget {
  const _Live(this.uuid);
  final String uuid;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncView(
    value: ref.watch(usageProvider(uuid)),
    onRetry: () => ref.invalidate(usageProvider(uuid)),
    loading: const SkeletonList(rows: 2),
    data: (history) {
      final u = history.latest;
      if (u == null) return Text('Waiting for the first reading.', style: context.t.dim);
      String of(int? used, int? total) => used == null ? '–' : '${bytes(used)} of ${bytes(total)}';
      final memory = _share(u.memUsed, u.memTotal), disk = _share(u.diskUsed, u.diskTotal);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppGrid(
            minWidth: 220,
            children: [
              UsageBar(label: 'CPU', percent: u.cpuPercent, text: percent(u.cpuPercent)),
              UsageBar(label: 'Memory', percent: memory, text: of(u.memUsed, u.memTotal)),
              UsageBar(label: 'Disk', percent: disk, text: of(u.diskUsed, u.diskTotal)),
            ],
          ),
          const SizedBox(height: 14),
          AppGrid(
            children: [
              _chart(context, 'CPU', [for (final s in history.samples) s.cpuPercent]),
              _chart(context, 'Memory', [for (final s in history.samples) _share(s.memUsed, s.memTotal)]),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            [
              if (u.load1 != null) 'Load ${u.load1!.toStringAsFixed(2)}',
              if (u.uptime != null) 'up ${u.uptime!.inDays > 0 ? count(u.uptime!.inDays, 'day') : duration(u.uptime)}',
            ].join(' · '),
            style: context.t.caption,
          ),
        ],
      );
    },
  );

  Widget _chart(BuildContext context, String label, List<double?> values) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: context.t.caption),
      const SizedBox(height: 6),
      UsageChart(values: values, label: label),
    ],
  );
}
