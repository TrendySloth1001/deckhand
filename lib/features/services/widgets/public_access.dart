import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/app_lock.dart';
import '../../../core/api/json.dart';
import '../../../ui/ui.dart';
import '../data/part_fields.dart';
import '../data/repository.dart';
import '../data/service.dart';

/// Whether a database of the service can be reached from the internet. Coolify starts and stops its
/// proxy only when access is turned on or off. A port changed in between would be saved but not
/// opened, so the port is asked for when turning it on.
class PartPublicAccess extends ConsumerWidget {
  const PartPublicAccess(this.part, this.service, {super.key});
  final ServicePart part;
  final Service? service;

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final ok = await showFormSheet(
      context,
      title: 'Make public',
      subtitle: 'Opens a port on the server for this database.',
      fields: publicFields,
      initial: {for (final f in publicFields) f.key: part.json.integer(f.key)},
      changesOnly: false,
      saveLabel: 'Continue',
      onSave: (values) async {
        final sure = await confirmAction(
          context,
          title: 'Open to the internet?',
          text:
              'Anyone can try to log in to ${part.name} on port ${values['public_port']}. Only its password protects the data. Use a strong one, and close access again when you are done.',
          button: 'Make public',
          danger: true,
        );
        if (sure == null || !await ref.read(appLockProvider.notifier).confirm('Make ${part.name} public')) {
          throw const FormatException('Nothing was saved.');
        }
        await ref.read(servicesProvider).updatePart(part.key, {...values, 'is_public': true});
      },
    );
    if (!ok || !context.mounted) return;
    toast(context, 'Public access is on', tone: Tone.success);
    reloadService(ref, part.key.service);
  }

  Future<void> _close(BuildContext context, WidgetRef ref) async {
    final ok = await confirmAction(
      context,
      title: 'Make ${part.name} private?',
      text: 'Connections from outside the server stop working. Apps on the same server are not affected.',
      button: 'Make private',
    );
    if (ok == null || !context.mounted) return;
    await runAction(
      context,
      () => ref.read(servicesProvider).updatePart(part.key, {'is_public': false}),
      done: 'Public access is off',
    );
    if (context.mounted) reloadService(ref, part.key.service);
  }

  String? get _address {
    final ip = service?.server?.str('ip'), port = part.json.integer('public_port');
    // Coolify's own server goes by a name that only works inside Docker.
    return ip == null || port == null || ip == 'host.docker.internal' ? null : '$ip:$port';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final public = part.isPublic, address = _address;
    return AppSection(
      title: 'Public access',
      subtitle: public ? 'To change the port, make it private first.' : null,
      padded: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppRows(
            children: [
              DetailRow(
                'Access',
                public ? 'Public' : 'Private',
                child: StatusBadge.text(
                  public ? 'Open to the internet' : 'Private',
                  public ? Tone.warning : Tone.neutral,
                ),
              ),
              if (public) ...[
                for (final f in publicFields) DetailRow.forField(f, part.json.integer(f.key)),
                if (address != null) DetailRow('Public address', address, copyable: true),
              ],
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: public
                  ? AppButton('Make private', icon: LucideIcons.lock, onPressed: () => _close(context, ref))
                  : AppButton('Make public', icon: LucideIcons.globe, onPressed: () => _open(context, ref)),
            ),
          ),
        ],
      ),
    );
  }
}
