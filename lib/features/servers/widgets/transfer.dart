import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/auth/app_lock.dart';
import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/server.dart';
import '../data/servers_repository.dart';
import 'common.dart';

/// Hands the server over to another Coolify. What runs on it keeps running.
class TransferSection extends ConsumerWidget {
  const TransferSection(this.server, {super.key});
  final Server server;

  PartKey get _part => (server.uuid, ServerPart.transfer);

  Future<void> _start(BuildContext context, WidgetRef ref) async {
    final ok = await showFormSheet(
      context,
      title: 'Transfer server',
      subtitle: 'The other Coolify then manages it. This one stops doing so.',
      saveLabel: 'Transfer',
      changesOnly: false,
      fields: [
        FieldSpec(
          'target_url',
          'Address of the other Coolify',
          required: true,
          hint: 'https://coolify.example.com',
          validate: (v) => v is String && !v.startsWith('https://') ? 'Use an https address.' : null,
        ),
        const FieldSpec(
          'target_token',
          'API token of the other Coolify',
          kind: FieldKind.secret,
          required: true,
          help: 'With root permission, or write and deploy. It is used only for this.',
        ),
      ],
      onSave: (values) async {
        // Secrets and settings leave this Coolify, so the phone's owner has to agree.
        if (!await ref.read(appLockProvider.notifier).confirm('Transfer ${server.name}')) {
          throw const FormatException('Not confirmed, so nothing was sent.');
        }
        await ref.read(serversRepositoryProvider).migrate(server.uuid, values);
      },
    );
    if (!ok) return;
    ref.invalidate(serverPartProvider(_part));
    if (context.mounted) toast(context, 'Transfer started', tone: Tone.success);
  }

  static ResourceStatus _status(Json? transfer, Json? migration) {
    if (transfer?.str('status') == 'transferred') return const ResourceStatus('Transferred away', Tone.warning);
    return switch (migration?.str('status')) {
      null => const ResourceStatus('Managed here', Tone.success),
      'running' => const ResourceStatus('Transferring', Tone.accent, changing: true),
      'succeeded' => const ResourceStatus('Transferred', Tone.success),
      'failed' => const ResourceStatus('Transfer failed', Tone.error),
      _ => const ResourceStatus('Result not known', Tone.warning),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => PartView(
    _part,
    builder: (context, data) {
      final transfer = data.object('transfer'), migration = data.object('migration');
      final target = migration?.str('target_url') ?? transfer?.str('target_instance_url');
      final log = [for (final l in migration?['log'] as List? ?? const []) l is Map ? '${l['message'] ?? l}' : '$l'];
      final away = transfer?.str('status') == 'transferred', running = migration?.str('status') == 'running';
      return [
        AppSection(
          title: 'Transfer',
          subtitle: 'Move this server to another Coolify. What runs on it keeps running.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StatusBadge(_status(transfer, migration)),
              if (target != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('To $target', style: context.t.dim),
                ),
              if (migration?.date('started_at') != null)
                Text('Started ${dateTime(migration!.date('started_at'))}', style: context.t.caption),
              if (migration?.str('error') != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Callout(migration!.str('error')!, tone: Tone.error),
                ),
              if (log.isNotEmpty)
                Padding(padding: const EdgeInsets.only(top: 10), child: CodeView(log.join('\n'), maxHeight: 200)),
              if (!away && !running)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: AppButton(
                      'Transfer server',
                      icon: LucideIcons.arrowRightLeft,
                      onPressed: () => _start(context, ref),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (away)
          WebsiteSection(path: '/server/${server.uuid}', text: "Taking the server back is not part of Coolify's API."),
      ];
    },
  );
}
