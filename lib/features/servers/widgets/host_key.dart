import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/items.dart';
import '../data/server.dart';
import '../data/servers_repository.dart';

/// Which key proves that the server is the right one, and what to do when it changes.
class HostKeySection extends ConsumerWidget {
  const HostKeySection(this.server, {super.key});
  final Server server;

  static List<String> _prints(Json s, String key) => [for (final p in s[key] as List? ?? const []) '$p'];

  void _changed(WidgetRef ref) {
    ref.read(watchCloselyProvider(server.uuid).notifier).start();
    ref.invalidateServer(server.uuid);
  }

  Future<void> _trustPending(BuildContext context, WidgetRef ref, String key, String prints) async {
    final ok = await confirmAction(
      context,
      title: 'Trust the new key?',
      text:
          'Only do this if you reinstalled the server or changed its key. Otherwise someone may be in between. The new key is $prints.',
      button: 'Trust it',
      danger: true,
    );
    if (ok == null || !context.mounted) return;
    await runAction(
      context,
      () => ref.read(serversRepositoryProvider).resetHostKey(server.uuid, key: key),
      done: 'Coolify trusts the new key',
    );
    _changed(ref);
  }

  Future<void> _reset(BuildContext context, WidgetRef ref) async {
    final ok = await confirmAction(
      context,
      title: 'Reset the host key?',
      text: 'Coolify forgets this key and trusts the one that the server sends next.',
      button: 'Reset',
      danger: true,
    );
    if (ok == null || !context.mounted) return;
    await runAction(
      context,
      () => ref.read(serversRepositoryProvider).resetHostKey(server.uuid),
      done: 'Host key reset',
    );
    _changed(ref);
  }

  Future<void> _enter(BuildContext context, WidgetRef ref) async {
    final ok = await showFormSheet(
      context,
      title: 'Set the host key',
      changesOnly: false,
      fields: const [
        FieldSpec(
          'ssh_host_key',
          'SSH host key',
          kind: FieldKind.code,
          required: true,
          hint: 'ssh-ed25519 AAAA…',
          help: 'The public key of the server, as in known_hosts. On the server: cat /etc/ssh/ssh_host_*_key.pub',
        ),
      ],
      onSave: (v) => ref.read(serversRepositoryProvider).resetHostKey(server.uuid, key: v['ssh_host_key'] as String?),
    );
    if (!ok) return;
    _changed(ref);
    if (context.mounted) toast(context, 'Host key saved', tone: Tone.success);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = server.settings;
    final trusted = _prints(s, 'ssh_host_key_fingerprints'), pending = _prints(s, 'ssh_host_key_pending_fingerprints');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (pending.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Callout(
              'It now sends ${pending.join(', ')}. This is normal after a reinstall, and a warning sign otherwise.',
              title: 'The host key of this server changed',
              tone: Tone.warning,
              // Without the key itself, a reset would trust whatever comes next, so it must not be called the same.
              action: switch (s.str('ssh_host_key_pending')) {
                final key? => AppButton(
                  'Trust the new key',
                  onPressed: () => _trustPending(context, ref, key, pending.join(', ')),
                ),
                null => AppButton('Reset the host key', onPressed: () => _reset(context, ref)),
              },
            ),
          ),
        AppSection(
          title: 'SSH host key',
          subtitle: 'Proves that Coolify talks to the right server.',
          padded: false,
          actions: [
            AppIconButton(
              LucideIcons.ellipsis,
              label: 'Host key actions',
              onPressed: () => showActions(
                context,
                title: 'SSH host key',
                actions: [
                  SheetAction('Set a key', LucideIcons.keyRound, () => _enter(context, ref)),
                  SheetAction('Reset', LucideIcons.rotateCcw, () => _reset(context, ref), danger: true),
                ],
              ),
            ),
          ],
          child: AppRows(
            children: [
              DetailRow('Fingerprint', trusted.join('\n'), copyable: true, emptyText: 'No key yet'),
              if (trusted.isNotEmpty)
                DetailRow(
                  'Trusted since',
                  '${dateTime(s.date('ssh_host_key_trusted_at'))}${s.str('ssh_host_key_source') == 'manual' ? ', set by hand' : ''}',
                ),
              if (s.boolean('is_ssh_host_key_check_disabled') != null)
                DetailRow(
                  'When the key changes',
                  s.boolean('is_ssh_host_key_check_disabled') == true
                      ? 'The check is off'
                      : s.boolean('is_ssh_host_key_check_enforced') == true
                      ? 'Refuse to connect'
                      : 'Warn and connect',
                ),
            ],
          ),
        ),
      ],
    );
  }
}
