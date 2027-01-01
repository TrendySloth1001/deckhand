import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/json.dart';
import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../core/ssh/ssh.dart';
import '../../../ui/ui.dart';
import '../data/servers_repository.dart';
import '../screens/tabs/resources_tab.dart' show resourceLink;

/// The resource a container belongs to. Coolify puts the uuid in the name of every container it starts.
Json? ownerOf(String container, List<Json> resources) => resources
    .where(
      (r) => switch (r.str('uuid')) {
        final String id when id.isNotEmpty => container.contains(id),
        _ => false,
      },
    )
    .firstOrNull;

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
        data: (on) => on ? _Live(uuid) : SshOffer(uuid),
      ),
    );
  }
}

/// Says what SSH is needed for, and opens its setup.
class SshOffer extends StatelessWidget {
  const SshOffer(this.uuid, {super.key});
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
          _Graphs(history.samples),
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
}

class _Graphs extends StatefulWidget {
  const _Graphs(this.samples);
  final List<ServerUsage> samples;
  @override
  State<_Graphs> createState() => _GraphsState();
}

class _GraphsState extends State<_Graphs> {
  /// In minutes. What is older than half an hour isn't kept.
  int _last = 5;

  @override
  Widget build(BuildContext context) {
    final until = widget.samples.last.at;
    final shown = [
      for (final s in widget.samples)
        if (until.difference(s.at).inSeconds <= _last * 60) s,
    ];
    final times = [for (final s in shown) s.at];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSegmented<int>(
          options: const [Option(5, '5 min'), Option(15, '15 min'), Option(30, '30 min')],
          value: _last,
          onChanged: (v) => setState(() => _last = v),
        ),
        const SizedBox(height: 14),
        AppGrid(
          children: [
            ChartBlock(
              'CPU',
              UsageChart(
                label: 'CPU',
                times: times,
                lines: [
                  ChartLine('CPU', [for (final s in shown) s.cpuPercent]),
                ],
              ),
            ),
            ChartBlock(
              'Memory',
              UsageChart(
                label: 'Memory',
                times: times,
                lines: [
                  ChartLine('Memory', [for (final s in shown) _share(s.memUsed, s.memTotal)]),
                ],
              ),
            ),
            if (shown.any((s) => s.netIn != null))
              ChartBlock(
                'Network',
                UsageChart(
                  label: 'Network',
                  times: times,
                  unit: ChartUnit.speed,
                  lines: [
                    ChartLine('In', [for (final s in shown) s.netIn]),
                    ChartLine('Out', [for (final s in shown) s.netOut], tone: Tone.warning),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text('Touch a graph to read it. They cover the time this page was open.', style: context.t.caption),
      ],
    );
  }
}

/// The containers that use most on a server, under the names of the resources they belong to.
class BusiestSection extends ConsumerWidget {
  const BusiestSection(this.uuid, {super.key});
  final String uuid;
  static const _most = 8;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(sshReadyProvider(uuid)).value != true) return const SizedBox.shrink();
    final history = ref.watch(usageProvider(uuid)).value;
    if (history == null || history.containers.isEmpty) return const SizedBox.shrink();
    final resources = ref.watch(serverResourcesProvider(uuid)).value ?? const <Json>[];
    final found = [...history.containers]..sort((a, b) => (b.memUsed ?? 0).compareTo(a.memUsed ?? 0));
    return AppSection(
      title: 'Using most memory',
      subtitle:
          '${count(found.length, 'container')} running, ${bytes(found.fold<int>(0, (n, c) => n + (c.memUsed ?? 0)))} together',
      padded: false,
      child: AppRows(
        children: [
          for (final c in found.take(_most))
            () {
              final owner = ownerOf(c.name, resources);
              return AppRow(
                title: owner?.str('name') ?? c.name,
                subtitle: Text('CPU ${percent(c.cpuPercent)}'),
                trailing: Text(bytes(c.memUsed), style: context.t.dim),
                onTap: owner == null ? null : () => context.push(resourceLink(owner).$1),
              );
            }(),
        ],
      ),
    );
  }
}
