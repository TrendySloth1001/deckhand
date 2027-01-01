import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/api/json.dart';
import '../../../../core/format/format.dart';
import '../../../../core/ssh/ssh.dart';
import '../../../../core/ssh/ssh_setup.dart';
import '../../../../ui/ui.dart';
import '../../data/location.dart';
import '../../data/server.dart';
import '../../data/servers_repository.dart';
import '../../data/system_specs.dart';
import '../../widgets/common.dart';
import '../../widgets/given_used.dart';
import '../../widgets/usage.dart';

/// What the server is, where it runs, and what it was given next to what is really used.
class SystemTab extends ConsumerWidget {
  const SystemTab(this.server, {super.key});
  final Server server;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uuid = server.uuid;
    return AsyncView(
      value: ref.watch(sshReadyProvider(uuid)),
      onRetry: () => ref.invalidate(sshReadyProvider(uuid)),
      data: (ready) => !ready
          ? AppSection(title: 'System', child: SshOffer(uuid))
          : AsyncView(
              value: ref.watch(systemSpecsProvider(uuid)),
              onRetry: () => ref.invalidate(systemSpecsProvider(uuid)),
              data: (specs) => _System(server, specs),
            ),
    );
  }
}

String _amount(double v) => bytes(v);

class _System extends ConsumerWidget {
  const _System(this.server, this.specs);
  final Server server;
  final SystemSpecs specs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = specs, usage = ref.watch(usageProvider(server.uuid)).value?.latest;
    final about = [?s.host, ?s.processor].join(' · ');
    return SectionStack([
      SummaryCard(
        tone: server.ready ? Tone.success : Tone.warning,
        title: s.kind,
        text: about.isEmpty ? s.os ?? 'Linux' : about,
        metrics: [
          if (s.threads != null) Metric(s.isReal ? 'Threads' : 'Processors', s.threads!),
          if (s.memGiven ?? s.memTotal case final m?) Metric('Memory', bytes(m)),
          if (s.diskGiven ?? s.diskReady case final d?) Metric('Disk', bytes(d)),
        ],
      ),
      AppGrid(minWidth: 440, children: [_GivenAndUsed(s, usage), _Where(server, s)]),
      if (s.limits.isNotEmpty) _Apps(server.uuid, s),
      _details(s, usage),
    ]);
  }

  Widget _details(SystemSpecs s, ServerUsage? usage) => AppSection(
    title: 'Details',
    padded: false,
    child: AppRows(
      children: [
        if (s.processor != null) FactRow(LucideIcons.cpu, 'Processor', s.processor!),
        if (s.cores != null && s.threads != null)
          FactRow(LucideIcons.grid2x2, 'Cores', '${s.cores}, with ${count(s.threads!, 'thread')}'),
        for (final d in s.disks)
          FactRow(
            LucideIcons.hardDrive,
            'Disk ${d.name}',
            // A virtual disk says what it likes about this.
            [bytes(d.size), if (s.isReal && d.spins != null) d.spins! ? 'hard disk' : 'SSD'].join(', '),
          ),
        FactRow(
          LucideIcons.arrowLeftRight,
          'Swap',
          s.swapTotal == null ? 'None' : '${bytes(s.swapUsed)} of ${bytes(s.swapTotal)}',
        ),
        if (s.os != null) FactRow(LucideIcons.monitor, 'System', s.os!),
        if (s.kernel != null) FactRow(LucideIcons.binary, 'Kernel', s.kernel!),
        if (s.arch != null) FactRow(LucideIcons.layers, 'Architecture', s.arch!),
        if (s.docker != null) FactRow(LucideIcons.container, 'Docker', s.docker!),
        if (usage?.uptime case final up?)
          FactRow(LucideIcons.clock, 'Running for', up.inDays > 0 ? count(up.inDays, 'day') : duration(up)),
      ],
    ),
  );
}

class _GivenAndUsed extends StatelessWidget {
  const _GivenAndUsed(this.s, this.usage);
  final SystemSpecs s;
  final ServerUsage? usage;

  @override
  Widget build(BuildContext context) {
    final threads = s.threads?.toDouble(), cpu = usage?.cpuPercent;
    final given = s.diskGiven, ready = s.diskReady;
    final spare = given == null || ready == null ? 0 : given - ready;
    final taken = s.memTaken ?? 0;
    return AppSection(
      title: 'Given and used',
      subtitle: 'The figures in use are live',
      padded: false,
      child: AppRows(
        children: [
          GivenUsed(
            icon: LucideIcons.cpu,
            title: 'Processor',
            given: threads,
            used: cpu == null || threads == null ? null : cpu / 100 * threads,
            show: (v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1),
            note: usage?.load1 == null ? null : 'Load ${usage!.load1!.toStringAsFixed(2)}',
          ),
          GivenUsed(
            icon: LucideIcons.memoryStick,
            title: 'Memory',
            given: s.memGiven?.toDouble(),
            ready: s.memTotal?.toDouble(),
            used: usage?.memUsed?.toDouble(),
            show: _amount,
            note: taken > 1 << 28
                ? 'The machine it runs on has taken back ${bytes(taken)} for now, and it counts as in use.'
                : null,
          ),
          GivenUsed(
            icon: LucideIcons.hardDrive,
            title: 'Disk',
            given: given?.toDouble(),
            ready: ready?.toDouble(),
            readyLabel: 'Set up',
            used: s.diskUsed?.toDouble(),
            show: _amount,
            note: given != null && spare > given / 10 ? '${bytes(spare)} was given but is not set up for files.' : null,
          ),
        ],
      ),
    );
  }
}

class _Where extends ConsumerWidget {
  const _Where(this.server, this.s);
  final Server server;
  final SystemSpecs s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final place = ref.watch(placeProvider(server.uuid));
    final host = ref.watch(sshSetupProvider(server.uuid)).value?.target.host;
    Future<void> find() => runAction(context, () => ref.read(placeProvider(server.uuid).notifier).find());
    return AppSection(
      title: 'Where it runs',
      padded: false,
      actions: [if (place == null) AppButton('Find location', icon: LucideIcons.mapPin, onPressed: find)],
      child: AppRows(
        children: [
          if (place?.name != null) FactRow(LucideIcons.mapPin, 'Location', place!.name!),
          if (place?.company ?? server.cloud?.name case final company?)
            FactRow(LucideIcons.building2, 'Network', company),
          if (s.host != null) FactRow(LucideIcons.boxes, 'Runs on', s.host!),
          if (s.isReal && (s.maker ?? s.product) != null)
            FactRow(LucideIcons.server, 'Made by', {?s.maker, ?s.product}.join(' ')),
          if (host != null) FactRow(LucideIcons.globe, 'Address', host),
          if (s.hostName != null) FactRow(LucideIcons.tag, 'Name', s.hostName!),
          if (s.zone != null) FactRow(LucideIcons.clock, 'Time zone', s.zone!),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              place == null
                  ? 'Finding the location sends the address of this server to $locationService, a public service. Nothing else is sent.'
                  : 'Location and network come from $locationService. It knows the area, not the building, and can be wrong.',
              style: context.t.caption,
            ),
          ),
        ],
      ),
    );
  }
}

/// The limits of all containers against the memory there is, then each with what it really uses.
class _Apps extends ConsumerStatefulWidget {
  const _Apps(this.uuid, this.s);
  final String uuid;
  final SystemSpecs s;

  @override
  ConsumerState<_Apps> createState() => _AppsState();
}

class _AppsState extends ConsumerState<_Apps> {
  static const _few = 8;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.s, c = context.c;
    final live = {
      for (final x in ref.watch(usageProvider(widget.uuid)).value?.containers ?? const <ContainerUsage>[]) x.name: x,
    };
    final resources = ref.watch(serverResourcesProvider(widget.uuid)).value ?? const <Json>[];
    final rows = [...s.limits]
      ..sort((a, b) {
        final by = (live[b.name]?.memUsed ?? 0).compareTo(live[a.name]?.memUsed ?? 0);
        return by != 0 ? by : a.name.compareTo(b.name);
      });
    final promised = s.memPromised, has = s.memTotal ?? 0;
    final times = has == 0 ? 0.0 : promised / has;
    final used = live.values.fold<int>(0, (n, x) => n + (x.memUsed ?? 0));
    final more = rows.length - _few;
    return AppSection(
      title: 'Memory limits of apps',
      subtitle: [count(rows.length, 'container'), if (s.unlimited > 0) '${s.unlimited} without a limit'].join(', '),
      padded: false,
      actions: [
        if (more > 1)
          AppButton(
            _all ? 'Show less' : 'Show all',
            onPressed: () {
              setState(() => _all = !_all);
              return null;
            },
          ),
      ],
      child: AppRows(
        children: [
          if (promised > 0 && has > 0)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  _Compare([
                    ('Allowed together', promised, times > 1 ? c.warning : c.accentText),
                    ('The server has', has, c.fgFaint),
                    if (live.isNotEmpty) ('Apps really use', used, c.success),
                  ]),
                  Text(
                    times > 1
                        ? 'Apps may use ${times.toStringAsFixed(1)} times the memory there is. That works while most stay far below their limit, but the server can run out if many get busy at once.'
                        : 'All limits fit in the memory there is.',
                    style: context.t.caption,
                  ),
                ],
              ),
            ),
          for (final l in _all || more <= 1 ? rows : rows.take(_few))
            _AppLimit(ownerOf(l.name, resources)?.str('name') ?? l.name, l, live[l.name]?.memUsed),
        ],
      ),
    );
  }
}

/// Amounts as bars with the same scale.
class _Compare extends StatelessWidget {
  const _Compare(this.bars);
  final List<(String, int, Color)> bars;

  @override
  Widget build(BuildContext context) {
    final most = bars.fold(1, (n, b) => math.max(n, b.$2));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 9,
      children: [
        for (final (label, value, color) in bars)
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(label, style: context.t.dim)),
                    Text(bytes(value), style: context.t.body.copyWith(fontWeight: FontWeight.w500)),
                  ],
                ),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: (value / most).clamp(0.012, 1),
                  child: Container(
                    height: 10,
                    decoration: BoxDecoration(color: color, borderRadius: context.look.round(4)),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _AppLimit extends StatelessWidget {
  const _AppLimit(this.name, this.limit, this.used);
  final String name;
  final ContainerLimit limit;
  final int? used;

  @override
  Widget build(BuildContext context) {
    final max = limit.memory;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: context.look.space(10)),
      child: max == null
          ? MergeSemantics(
              child: Row(
                children: [
                  Expanded(
                    child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.t.caption),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('${bytes(used)}, no limit', textAlign: TextAlign.end, style: context.t.dim),
                  ),
                ],
              ),
            )
          : UsageBar(
              label: name,
              percent: used == null ? null : used! * 100 / max,
              text: '${bytes(used)} of ${bytes(max)}',
            ),
    );
  }
}
