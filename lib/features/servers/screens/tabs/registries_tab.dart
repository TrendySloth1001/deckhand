import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/api/api_client.dart';
import '../../../../core/api/json.dart';
import '../../../../core/auth/app_lock.dart';
import '../../../../ui/ui.dart';
import '../../data/server.dart';
import '../../data/servers_repository.dart';
import '../../widgets/common.dart';

class RegistriesTab extends ConsumerWidget {
  const RegistriesTab(this.server, {super.key});
  final Server server;

  PartKey get _part => (server.uuid, ServerPart.registries);

  Future<void> _logIn(BuildContext context, WidgetRef ref, {Json? row}) async {
    final ok = await showFormSheet(
      context,
      title: row == null ? 'Log in to a registry' : 'Log in to ${row.str('registry')}',
      subtitle: 'Docker keeps the login on the server. Coolify does not save the password.',
      saveLabel: 'Log in',
      changesOnly: false,
      initial: {'registry': row?.str('registry'), 'username': row?.str('username')},
      fields: const [
        FieldSpec('registry', 'Registry', required: true, hint: 'ghcr.io'),
        FieldSpec('username', 'Username', required: true),
        FieldSpec('password', 'Password or token', kind: FieldKind.secret, required: true),
      ],
      onSave: (values) => ref.read(serversRepositoryProvider).logIn(server.uuid, values),
    );
    if (!ok) return;
    ref.invalidate(serverPartProvider(_part));
    if (context.mounted) toast(context, 'Logged in', tone: Tone.success);
  }

  Future<void> _logOut(BuildContext context, WidgetRef ref, String registry) async {
    final ok = await confirmAction(
      context,
      title: 'Log out of $registry?',
      text: 'Private images from this registry can no longer be pulled on this server.',
      button: 'Log out',
      danger: true,
    );
    if (ok == null || !context.mounted) return;
    if (!await ref.read(appLockProvider.notifier).confirm('Log out of $registry') || !context.mounted) return;
    await runAction(
      context,
      () => ref.read(serversRepositoryProvider).logOut(server.uuid, registry),
      done: 'Logged out',
    );
    ref.invalidate(serverPartProvider(_part));
  }

  Future<void> _check(BuildContext context, WidgetRef ref, String registry) async {
    String? said;
    final ok = await runAction(
      context,
      () async => said = await ref.read(serversRepositoryProvider).checkLogin(server.uuid, registry),
    );
    if (ok && context.mounted) toast(context, said ?? 'The login works', tone: Tone.success);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final error = ref.watch(serverPartProvider(_part)).error;
    final logIn = AppButton('Log in', icon: LucideIcons.plus, onPressed: () => _logIn(context, ref));
    // The list names accounts, so Coolify needs read:sensitive for it. Logging in works without.
    if (error != null && unwrapError(error) is ApiException && (unwrapError(error) as ApiException).status == 403) {
      return EmptyState(
        icon: LucideIcons.lock,
        title: "Your token can't read the logins",
        text: 'Seeing them needs the read:sensitive permission. You can still log in to a registry.',
        action: logIn,
      );
    }
    return PartView(
      _part,
      builder: (context, data) {
        final rows = data.objects('registries');
        return [
          if (data.str('error') != null) Callout(data.str('error')!, tone: Tone.warning),
          AppSection(
            title: 'Docker registries',
            subtitle: 'Logins for private images',
            actions: [logIn],
            padded: false,
            child: rows.isEmpty
                ? const EmptyState(
                    icon: LucideIcons.package,
                    title: 'Not logged in anywhere',
                    text: 'Public images do not need a login.',
                  )
                : AppRows(children: [for (final r in rows) _row(context, ref, r)]),
          ),
        ];
      },
    );
  }

  Widget _row(BuildContext context, WidgetRef ref, Json r) {
    final name = r.str('registry') ?? '';
    final on = r.boolean('logged_in');
    final usedBy = r.objects('used_by').map((u) => u.str('name')).nonNulls;
    return AppRow(
      title: name,
      leading: const RowIcon(LucideIcons.package),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          StatusBadge.text(
            on == null
                ? 'Unknown'
                : on
                ? ['Logged in', if (r.str('username') != null) 'as ${r.str('username')}'].join(' ')
                : 'Not logged in',
            on == true ? Tone.success : Tone.neutral,
            small: true,
          ),
          if (usedBy.isNotEmpty) Text('Used by ${usedBy.join(', ')}', maxLines: 2, overflow: TextOverflow.ellipsis),
        ],
      ),
      onTap: () => showActions(
        context,
        title: name,
        actions: [
          if (on == true) SheetAction('Check login', LucideIcons.circleCheck, () => _check(context, ref, name)),
          SheetAction(on == true ? 'Change login' : 'Log in', LucideIcons.keyRound, () => _logIn(context, ref, row: r)),
          if (on == true) SheetAction('Log out', LucideIcons.logOut, () => _logOut(context, ref, name), danger: true),
        ],
      ),
    );
  }
}
