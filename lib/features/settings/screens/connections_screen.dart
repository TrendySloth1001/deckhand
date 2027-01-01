import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/app_lock.dart';
import '../../../core/auth/session.dart';
import '../../../core/router.dart';
import '../../../core/ssh/old_keys.dart';
import '../../../core/ssh/old_keys_section.dart';
import '../../../ui/ui.dart';
import '../data/website.dart';
import '../widgets/rows.dart';

/// Every Coolify this phone is signed in to.
class ConnectionsScreen extends ConsumerWidget {
  const ConnectionsScreen({super.key});

  Future<void> _switch(BuildContext context, WidgetRef ref, Connection c) async {
    // The screens below show the other Coolify, so start again from its home.
    final router = GoRouter.of(context);
    if (await runAction(context, () => ref.read(sessionProvider.notifier).switchTo(c.id))) router.go(Routes.home);
  }

  Future<void> _rename(BuildContext context, WidgetRef ref, Connection c) async {
    final saved = await showFormSheet(
      context,
      title: 'Rename',
      fields: const [FieldSpec('name', 'Name', required: true)],
      initial: {'name': c.name},
      onSave: (v) => ref.read(sessionProvider.notifier).rename(c.id, v['name']! as String),
    );
    if (saved && context.mounted) toast(context, 'Renamed', tone: Tone.success);
  }

  Future<void> _replaceToken(BuildContext context, WidgetRef ref, Connection c) async {
    final saved = await showFormSheet(
      context,
      title: 'Replace the token',
      subtitle: '${c.name}. Coolify checks the new token before the old one is dropped.',
      fields: const [FieldSpec('token', 'New API token', kind: FieldKind.secret, required: true, hint: '1|…')],
      changesOnly: false,
      onSave: (v) async {
        await ref.read(sessionProvider.notifier).replaceToken(c.id, v['token']! as String);
        await Clipboard.setData(const ClipboardData(text: ''));
      },
    );
    if (saved && context.mounted) toast(context, 'Token replaced. Revoke the old one in Coolify.', tone: Tone.success);
  }

  static String _sshLeft(List<String> servers) =>
      "These servers go on allowing this phone's SSH key: ${servers.join(', ')}. "
      'You can take it off first, in the SSH setup of each server. '
      'Otherwise Deckhand keeps the command that removes it, under Old SSH access.';

  Future<void> _signOut(BuildContext context, WidgetRef ref, Connection c) async {
    final session = ref.read(sessionProvider.notifier);
    final wasActive = ref.read(sessionProvider).value?.active?.id == c.id;
    final router = GoRouter.of(context);
    var servers = const <String>[];
    final known = await runAction(
      context,
      () async => servers = await ref.read(oldKeysProvider.notifier).placesOf(c.id),
    );
    if (!known) return;
    if (!context.mounted) return;
    final chosen = await confirmAction(
      context,
      title: 'Sign out of ${c.name}?',
      text:
          'Deckhand forgets this Coolify and its token. The token itself keeps working '
          'until you revoke it in Coolify, under Keys & Tokens, API Tokens.'
          '${servers.isEmpty ? '' : '\n\n${_sshLeft(servers)}'}',
      button: 'Sign out',
      danger: true,
      options: const [ConfirmOption('revoke', 'Then open API Tokens on the website')],
    );
    if (chosen == null || !context.mounted) return;
    // This screen is gone after signing out of the last Coolify, but the app around it stays.
    final root = Navigator.of(context, rootNavigator: true);
    if (!await runAction(context, () => session.signOut(c.id))) return;
    if (wasActive) router.go(Routes.home);
    if (chosen.contains('revoke') && root.mounted) {
      await openLink(root.context, Uri.parse('${c.baseUrl}${Website.apiTokens}'));
    }
  }

  void _actions(BuildContext context, WidgetRef ref, Connection c, {required bool active}) => showActions(
    context,
    title: c.name,
    actions: [
      if (!active) SheetAction('Switch to this', LucideIcons.arrowLeftRight, () => _switch(context, ref, c)),
      SheetAction('Rename', LucideIcons.pencil, () => _rename(context, ref, c)),
      SheetAction('Replace the token', LucideIcons.keyRound, () => _replaceToken(context, ref, c)),
      SheetAction('Open the website', LucideIcons.externalLink, () => openLink(context, Uri.parse(c.baseUrl))),
      SheetAction('Sign out', LucideIcons.logOut, () => _signOut(context, ref, c), danger: true),
    ],
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value ?? const Session();
    return AppPage(
      title: 'Connections',
      narrow: true,
      children: [
        AppSection(
          title: 'On this phone',
          padded: false,
          actions: [AppButton('Add', icon: LucideIcons.plus, onPressed: () => context.push(Routes.addConnection))],
          child: AppRows(
            children: [
              for (final c in session.connections)
                AppRow(
                  leading: const RowIcon(LucideIcons.server),
                  title: c.name,
                  subtitle: Text([c.baseUrl, ?c.teamName].join('\n')),
                  trailing: c.id == session.active?.id ? StatusBadge.text('In use', Tone.success) : null,
                  onTap: () => _actions(context, ref, c, active: c.id == session.active?.id),
                ),
            ],
          ),
        ),
        if (ref.watch(oldKeysProvider).value?.isNotEmpty ?? false) const OldKeysSection(),
        AppSection(
          title: 'App lock',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Lines(['Deckhand opens locked, and locks again after a minute away.']),
              const SizedBox(height: Gap.s),
              AppButton('Lock now', icon: LucideIcons.lock, onPressed: ref.read(appLockProvider.notifier).lock),
            ],
          ),
        ),
      ],
    );
  }
}
