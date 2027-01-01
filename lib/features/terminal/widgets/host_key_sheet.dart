import 'package:flutter/material.dart';

import '../../../core/ssh/ssh_connector.dart';
import '../../../ui/ui.dart';
import '../data/servers.dart';

const _showKeys = r'for k in /etc/ssh/ssh_host_*_key.pub; do ssh-keygen -lf "$k"; done';

/// Shows the key a server answered with. True only if the person says it is the right one.
/// With [old] it is a warning: the server used to have another key.
Future<bool> confirmHostKey(BuildContext context, TerminalServer server, HostKey seen, {HostKey? old}) async =>
    await showAppSheet<bool>(context, dismissible: false, builder: (_) => _HostKeySheet(server, seen, old)) ?? false;

class _HostKeySheet extends StatelessWidget {
  const _HostKeySheet(this.server, this.seen, this.old);
  final TerminalServer server;
  final HostKey seen;
  final HostKey? old;

  @override
  Widget build(BuildContext context) {
    final changed = old != null;
    void answer(bool v) => Navigator.pop(context, v);
    return SheetBody(
      title: changed ? 'The key of this server changed' : 'Is this your server?',
      onClose: () => answer(false),
      buttons: [
        AppButton('Cancel', expand: true, onPressed: () => answer(false)),
        AppButton(
          changed ? 'Trust new key' : 'Trust it',
          expand: true,
          kind: changed ? ButtonKind.danger : ButtonKind.primary,
          onPressed: () => answer(true),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (changed)
            const Callout(
              'This is normal after the server was reinstalled. Otherwise someone may be between you and the server, '
              'and would see all that you type. Only go on if you know why it changed.',
              tone: Tone.error,
            )
          else
            Text(
              'A server proves itself with a key. Deckhand remembers it and refuses to connect if it ever changes, '
              'so check it this once.',
              style: context.t.dim,
            ),
          const SizedBox(height: 12),
          if (old case final HostKey old) ...[
            _print(context, 'Until now (${old.label})', old),
            const SizedBox(height: 10),
          ],
          _print(context, changed ? 'Now (${seen.label})' : '${seen.label} fingerprint', seen),
          const SizedBox(height: 12),
          ?switch (server.knows(seen)) {
            true => const Callout('Coolify trusts the same key for this server.', tone: Tone.success),
            false => const Callout(
              'Coolify has another key on record for this server. It may be of another type. Compare it on the server.',
              tone: Tone.warning,
            ),
            null => null,
          },
          const SizedBox(height: 12),
          Text(
            'To compare, run this on the server. One of the lines must show the same fingerprint.',
            style: context.t.dim,
          ),
          const SizedBox(height: 6),
          const CodeView(_showKeys),
        ],
      ),
    );
  }

  Widget _print(BuildContext context, String label, HostKey key) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: context.t.caption),
      SelectableText(key.fingerprint, style: context.t.code),
    ],
  );
}
