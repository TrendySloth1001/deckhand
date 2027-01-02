import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/app_lock.dart';
import '../../../ui/ui.dart';
import '../data/database.dart';
import 'confirm.dart';
import 'database_fields.dart';

/// Whether the database can be reached from the internet. Coolify starts its proxy only when access
/// is turned on, so a new port needs off and on again: the port is asked for when turning it on.
class PublicAccessSection extends ConsumerWidget {
  const PublicAccessSection(this.db, {super.key});
  final Database db;

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final ok = await showFormSheet(
      context,
      title: 'Make public',
      subtitle: 'Opens a port on the server for this database.',
      fields: publicFields,
      initial: {'public_port': db.publicPort, 'public_port_timeout': db.json['public_port_timeout'] ?? 3600},
      changesOnly: false,
      saveLabel: 'Continue',
      onSave: (values) async {
        await warnBeforeSaving(
          context,
          title: 'Open to the internet?',
          text:
              'Anyone can try to log in to ${db.name} on port ${values['public_port']}. Only its password protects the data. Use a strong one, and close access again when you are done.',
          button: 'Make public',
        );
        if (!await ref.read(appLockProvider.notifier).confirm('Make ${db.name} public')) {
          throw const FormatException('Nothing was saved.');
        }
        await ref.read(databaseRepositoryProvider).update(db.uuid, {...values, 'is_public': true});
      },
    );
    if (!ok || !context.mounted) return;
    toast(context, 'Public access is on', tone: Tone.success);
    ref.invalidate(databaseProvider(db.uuid));
  }

  Future<void> _close(BuildContext context, WidgetRef ref) async {
    final ok = await confirmAction(
      context,
      title: 'Make ${db.name} private?',
      text: 'Connections from outside the server stop working. Apps on the same server are not affected.',
      button: 'Make private',
    );
    if (ok == null || !context.mounted) return;
    await runAction(
      context,
      () => ref.read(databaseRepositoryProvider).update(db.uuid, {'is_public': false}),
      done: 'Public access is off',
    );
    if (context.mounted) ref.invalidate(databaseProvider(db.uuid));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppSection(
    title: 'Public access',
    subtitle: db.isPublic ? 'To change the port, make it private first.' : null,
    padded: false,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppRows(
          children: [
            DetailRow(
              'Access',
              db.isPublic ? 'Public' : 'Private',
              child: StatusBadge.text(
                db.isPublic ? 'Open to the internet' : 'Private',
                db.isPublic ? Tone.warning : Tone.neutral,
              ),
            ),
            if (db.isPublic)
              for (final f in publicFields) DetailRow.forField(f, db.json[f.key]),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: db.isPublic
                ? AppButton('Make private', icon: LucideIcons.lock, onPressed: () => _close(context, ref))
                : AppButton('Make public', icon: LucideIcons.globe, onPressed: () => _open(context, ref)),
          ),
        ),
      ],
    ),
  );
}
