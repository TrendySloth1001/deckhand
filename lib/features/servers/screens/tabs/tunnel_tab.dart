import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/api/json.dart';
import '../../../../ui/ui.dart';
import '../../data/items.dart';
import '../../data/server.dart';
import '../../data/servers_repository.dart';
import '../../widgets/common.dart';

class TunnelTab extends ConsumerWidget {
  const TunnelTab(this.server, {super.key});
  final Server server;

  PartKey get _part => (server.uuid, ServerPart.tunnel);

  Future<void> _set(BuildContext context, WidgetRef ref, {required bool on}) async {
    final ok = await confirmAction(
      context,
      title: on ? 'Turn on the tunnel?' : 'Turn off the tunnel?',
      text: on
          ? 'Only do this if a Cloudflare tunnel already runs on the server and its SSH hostname is set as the address of this server. Otherwise Coolify loses the connection.'
          : 'Coolify connects to the server directly again. It loses the connection if the SSH port is closed or the address is not the real one.',
      button: on ? 'Turn on' : 'Turn off',
      danger: !on,
    );
    if (ok == null || !context.mounted) return;
    String? said;
    final done = await runAction(
      context,
      () async => said = await ref.read(serversRepositoryProvider).setTunnel(server.uuid, on: on),
    );
    ref.invalidate(serverPartProvider(_part));
    ref.invalidateServer(server.uuid);
    if (done && context.mounted) toast(context, said ?? 'Saved', tone: Tone.success);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (server.isCoolifyHost) {
      return const EmptyState(
        icon: LucideIcons.cloud,
        title: 'Not needed here',
        text: 'Coolify runs on this server, so it needs no tunnel to reach it.',
      );
    }
    return PartView(
      _part,
      builder: (context, t) {
        final on = t.boolean('is_cloudflare_tunnel') == true;
        return [
          AppSection(
            title: 'Cloudflare tunnel',
            subtitle: 'SSH goes through Cloudflare, so the SSH port can stay closed.',
            padded: false,
            actions: [AppButton(on ? 'Turn off' : 'Turn on', onPressed: () => _set(context, ref, on: !on))],
            child: AppRows(
              children: [
                DetailRow('Status', null, child: StatusBadge.text(on ? 'On' : 'Off', on ? Tone.success : Tone.neutral)),
                DetailRow('Address', t.str('ip'), copyable: true),
                if (t.str('ip_previous') != null)
                  DetailRow('Address before the tunnel', t.str('ip_previous'), copyable: true),
              ],
            ),
          ),
          WebsiteSection(
            path: '/server/${server.uuid}',
            text:
                "Letting Coolify set up a tunnel for you is not part of its API. Here you can turn on a tunnel that you made yourself.",
          ),
        ];
      },
    );
  }
}
