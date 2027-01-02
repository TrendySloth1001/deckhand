import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/api/json.dart';
import '../../../../core/format/format.dart';
import '../../../../ui/ui.dart';
import '../../../ask/data/subject.dart';
import '../../../ask/widgets/ask_card.dart';
import '../../data/items.dart';
import '../../data/server.dart';
import '../../data/servers_repository.dart';
import '../../widgets/common.dart';
import '../../widgets/usage.dart';

class OverviewTab extends ConsumerWidget {
  const OverviewTab(this.server, {super.key});
  final Server server;

  Future<void> _validate(BuildContext context, WidgetRef ref, {required bool install}) async {
    final ok = await runAction(
      context,
      () => ref.read(serversRepositoryProvider).validate(server.uuid, install: install),
      done: install ? 'Checking and installing. This can take a few minutes.' : 'Checking the server',
    );
    if (!ok) return;
    ref.read(watchCloselyProvider(server.uuid).notifier).start();
    ref.invalidateServer(server.uuid);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cloud = server.cloud;
    return SectionStack([
      if (server.disabled)
        const Callout('Coolify turned this server off because the plan allows fewer servers.', tone: Tone.warning),
      AppGrid(minWidth: 440, children: [_connection(context, ref), UsageSection(server.uuid)]),
      AskCard(AskSubject(SubjectKind.server, server.uuid, server.name)),
      BusiestSection(server.uuid),
      AppGrid(
        minWidth: 440,
        children: [
          AppSection(
            title: 'Details',
            padded: false,
            child: AppRows(
              children: [
                if (server.description != null) DetailRow('Description', server.description),
                DetailRow('Address', server.ip, copyable: true),
                DetailRow('SSH user and port', '${server.user}, port ${server.port}'),
                DetailRow('Role', serverRoles.where((o) => o.value == server.role).firstOrNull?.label ?? server.role),
                DetailRow('Proxy', proxyLabel(server.proxyType)),
                if (cloud != null)
                  DetailRow('Provider', [cloud.name, if (cloud.status != null) cloud.status!].join(', ')),
              ],
            ),
          ),
          _system(),
        ],
      ),
    ]);
  }

  Widget _connection(BuildContext context, WidgetRef ref) => AppSection(
    title: 'Connection',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatusBadge(server.status),
        const SizedBox(height: 4),
        Text(
          server.ready
              ? 'Coolify can reach this server and deploy to it.'
              : server.reachable
              ? 'Coolify can sign in, but Docker is missing or too old. Validate and install to fix that.'
              : "Coolify can't sign in over SSH. Check the address, the key and the firewall, then validate.",
          style: context.t.dim,
        ),
        if (server.validationLogs != null) ...[
          const SizedBox(height: 10),
          Text('Last check', style: context.t.caption),
          const SizedBox(height: 4),
          CodeView(server.validationLogs!, maxHeight: 160),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            AppButton(
              'Validate',
              icon: LucideIcons.circleCheck,
              onPressed: () => _validate(context, ref, install: false),
            ),
            AppButton(
              'Validate and install',
              icon: LucideIcons.download,
              onPressed: () async {
                final ok = await confirmAction(
                  context,
                  title: 'Validate and install?',
                  text: 'Coolify installs Docker and other missing packages on the server, and starts the proxy.',
                  button: 'Install',
                );
                if (ok != null && context.mounted) await _validate(context, ref, install: true);
                return null;
              },
            ),
          ],
        ),
      ],
    ),
  );

  Widget _system() {
    final m = server.metadata, s = server.settings;
    return AppSection(
      title: 'System',
      padded: false,
      child: AppRows(
        children: [
          DetailRow('Docker version', s.str('docker_version'), emptyText: 'Not known'),
          DetailRow('Compose version', s.str('compose_version'), emptyText: 'Not known'),
          if (m.str('os') != null) DetailRow('Operating system', m.str('os')),
          if (m.str('arch') != null) DetailRow('Architecture', m.str('arch')),
          if (m.str('kernel') != null) DetailRow('Kernel', m.str('kernel')),
          if (m.str('cpus') != null) DetailRow('CPU cores', m.str('cpus')),
          if (m.integer('memory_bytes') != null) DetailRow('Memory', bytes(m.integer('memory_bytes'))),
          if (m.str('uptime_since') != null) DetailRow('Up since', m.str('uptime_since')),
          DetailRow('Time zone', s.str('server_timezone')),
          DetailRow('Sentinel last reported', timeAgo(server.json.date('sentinel_updated_at'))),
        ],
      ),
    );
  }
}
