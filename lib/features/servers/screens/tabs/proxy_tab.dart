import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/api/json.dart';
import '../../../../ui/ui.dart';
import '../../data/items.dart';
import '../../data/server.dart';
import '../../data/servers_repository.dart';
import '../../widgets/common.dart';
import '../../widgets/secret_code.dart';

class ProxyTab extends ConsumerWidget {
  const ProxyTab(this.server, {super.key});
  final Server server;

  PartKey get _part => (server.uuid, ServerPart.proxy);

  Future<void> _restart(BuildContext context, WidgetRef ref) async {
    final ok = await confirmAction(
      context,
      title: 'Restart the proxy?',
      text: 'Everything on this server is unreachable for a few seconds.',
      button: 'Restart',
    );
    if (ok == null || !context.mounted) return;
    await runAction(
      context,
      () => ref.read(serversRepositoryProvider).restartProxy(server.uuid),
      done: 'Restarting the proxy',
    );
    ref.invalidate(serverPartProvider(_part));
  }

  Future<void> _switch(BuildContext context, WidgetRef ref, String? now) async {
    final to = await pickOption<Object>(context, title: 'Switch proxy', options: proxyTypes, selected: now);
    if (to == null || to.value == now || !context.mounted) return;
    final ok = await confirmAction(
      context,
      title: 'Switch to ${to.label}?',
      text:
          'Coolify stops the current proxy and starts the new one. Websites are unreachable until it runs, and changes to the configuration are not taken over.',
      button: 'Switch',
      danger: true,
    );
    if (ok == null || !context.mounted) return;
    await runAction(context, () => ref.savePart(_part, {'proxy_type': to.value}), done: 'Switching to ${to.label}');
    ref.invalidateServer(server.uuid);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => PartView(
    _part,
    builder: (context, p) {
      final type = p.str('proxy_type')?.toUpperCase();
      final managed = type != null && type != 'NONE';
      return [
        AppSection(
          title: 'Proxy',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(proxyLabel(type), style: context.t.title),
              const SizedBox(height: 4),
              if (managed)
                StatusBadge(ResourceStatus.parse(p.str('status')))
              else
                Text('Coolify does not manage a proxy on this server.', style: context.t.dim),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  if (managed)
                    AppButton('Restart', icon: LucideIcons.refreshCw, onPressed: () => _restart(context, ref)),
                  AppButton(
                    'Switch proxy',
                    icon: LucideIcons.arrowLeftRight,
                    onPressed: () => _switch(context, ref, type),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (managed) ...[_routing(context, ref, p), _configuration(context, ref, p)],
        WebsiteSection(
          path: '/server/${server.uuid}/proxy',
          text:
              'Starting and stopping the proxy, its logs, dynamic configurations and TLS certificates are not part of Coolify\'s API.',
        ),
      ];
    },
  );

  Widget _routing(BuildContext context, WidgetRef ref, Json p) => EditableSection(
    title: 'Routing',
    values: p,
    onSave: (changes) => ref.savePart(_part, changes),
    fields: [
      FieldSpec(
        'generate_exact_labels',
        'Generated labels',
        kind: FieldKind.select,
        help:
            'Labels for every supported proxy keep routing working when you switch. With labels for the active proxy only, redeploy everything after a switch.',
        options: const [Option(false, 'For all supported proxies'), Option(true, 'For the active proxy only')],
      ),
      const FieldSpec(
        'redirect_enabled',
        'Handle unknown requests',
        kind: FieldKind.toggle,
        help:
            'Shows your error page or redirects when a host is unknown or a service is stopped. Off gives a plain 503.',
      ),
      FieldSpec(
        'redirect_url',
        'Redirect URL',
        hint: 'https://example.com',
        help: 'Leave empty to answer with 503 instead.',
        visibleWhen: (v) => v['redirect_enabled'] == true,
      ),
      FieldSpec(
        'proxy_error_page',
        'Custom error page (HTML)',
        kind: FieldKind.code,
        help: 'One HTML file with its styles and images inside. A redirect URL is used before this page.',
        emptyText: "Coolify's own page",
        visibleWhen: (v) => v['redirect_enabled'] == true,
      ),
      if (p.str('proxy_type')?.toUpperCase() == 'TRAEFIK')
        const FieldSpec(
          'traefik_certificate_resolver',
          'Certificate resolver',
          hint: 'letsencrypt',
          help: 'Leave empty if Traefik uses your own certificates. Redeploy to apply it.',
        ),
    ],
  );

  Widget _configuration(BuildContext context, WidgetRef ref, Json p) {
    // Without read:sensitive the file is missing. Saving over a file that can't be seen would lose it.
    final visible = p.containsKey('configuration');
    return SecretCodeSection(
      title: 'Configuration',
      subtitle: 'The compose file of the proxy',
      values: p,
      savedText: 'Saved. Restart the proxy to use it.',
      onSave: visible
          ? (changes) async {
              final text = changes['configuration'] as String? ?? '';
              await ref.read(serversRepositoryProvider).saveProxyConfiguration(server.uuid, text);
              ref.invalidate(serverPartProvider(_part));
            }
          : null,
      fields: [
        FieldSpec(
          'configuration',
          'Compose file',
          kind: FieldKind.code,
          required: true,
          emptyText: visible ? 'Nothing saved yet. Coolify uses its default.' : hiddenText,
        ),
      ],
    );
  }
}
