import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../core/ssh/ssh.dart';
import '../../../ui/ui.dart';
import '../resource_ref.dart';
import '../widgets/common.dart';

/// Live usage for this resource's containers over SSH, and buttons to open a terminal in one.
class ContainersSection extends ConsumerWidget {
  const ContainersSection(this.resource, {super.key});
  final ResourceRef resource;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final server = resource.serverUuid;
    if (server == null) {
      return const AppSection(
        title: 'Containers',
        padded: false,
        child: Note("Coolify didn't say which server this runs on, so its containers can't be read."),
      );
    }
    final ready = ref.watch(sshReadyProvider(server));
    return AsyncView(
      value: ready,
      loading: const SkeletonList(rows: 2),
      onRetry: () => ref.invalidate(sshReadyProvider(server)),
      data: (ok) => ok ? _live(context, ref, server) : _setUp(context, ref, server),
    );
  }

  Widget _setUp(BuildContext context, WidgetRef ref, String server) => AppSection(
    title: 'Containers',
    padded: false,
    child: EmptyState(
      icon: LucideIcons.squareTerminal,
      title: 'SSH is not set up',
      text: 'Connect this phone to the server to see live usage and open a terminal in a container.',
      action: AppButton(
        'Set up SSH',
        onPressed: () async {
          await context.push(Routes.shell(server));
          if (context.mounted) ref.invalidate(sshReadyProvider(server));
          return null;
        },
      ),
    ),
  );

  Widget _live(BuildContext context, WidgetRef ref, String server) {
    final provider = usageProvider(server);
    return AppSection(
      title: 'Containers',
      padded: false,
      child: AsyncView(
        value: ref.watch(provider),
        loading: const SkeletonList(rows: 2),
        onRetry: () => ref.invalidate(provider),
        data: (usage) {
          // Coolify puts the uuid in the name of every container it starts.
          final mine = [
            for (final c in usage.containers)
              if (c.name.contains(resource.uuid)) c,
          ]..sort((a, b) => a.name.compareTo(b.name));
          if (mine.isEmpty) {
            return const EmptyState(
              icon: LucideIcons.box,
              title: 'No running containers',
              text: 'They show up here once this resource runs.',
            );
          }
          return AppRows(
            children: [for (final c in mine) _ContainerRow(c, history: usage, server: server, resource: resource)],
          );
        },
      ),
    );
  }
}

class _ContainerRow extends StatelessWidget {
  const _ContainerRow(this.usage, {required this.history, required this.server, required this.resource});
  final ContainerUsage usage;
  final UsageHistory history;
  final String server;
  final ResourceRef resource;

  @override
  Widget build(BuildContext context) {
    final used = usage.memUsed, limit = usage.memLimit;
    final past = history.of(usage.name);
    final times = [for (final s in history.containerSamples) s.at];
    final memory = used == null || limit == null || limit == 0 ? null : used / limit * 100;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.m, Gap.s, Gap.xs, Gap.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(usage.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.t.code),
              ),
              AppIconButton(
                LucideIcons.squareTerminal,
                label: 'Open a terminal in ${usage.name}',
                onPressed: () => context.push(Routes.shell(server, container: usage.name)),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: Gap.s),
            child: AppGrid(
              minWidth: 200,
              children: [
                UsageBar(label: 'CPU', percent: usage.cpuPercent, text: percent(usage.cpuPercent)),
                UsageBar(
                  label: 'Memory',
                  percent: memory,
                  text: limit == null ? bytes(used) : '${bytes(used)} of ${bytes(limit)}',
                ),
                if (past.nonNulls.length > 1) ...[
                  ChartBlock(
                    'CPU over time',
                    UsageChart(
                      label: 'CPU',
                      height: 90,
                      times: times,
                      lines: [
                        ChartLine('CPU', [for (final p in past) p?.cpuPercent]),
                      ],
                    ),
                  ),
                  ChartBlock(
                    'Memory over time',
                    UsageChart(
                      label: 'Memory',
                      height: 90,
                      times: times,
                      unit: ChartUnit.memory,
                      lines: [
                        ChartLine('Memory', [for (final p in past) p?.memUsed?.toDouble()]),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
