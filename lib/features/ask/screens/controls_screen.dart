import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../ui/ui.dart';
import '../data/commands.dart';
import '../data/conversation.dart';
import '../data/settings.dart';
import '../routes.dart';
import '../widgets/look.dart';

/// What Ask may do besides reading. Off means that Claude doesn't even know about it.
class ControlsScreen extends ConsumerWidget {
  const ControlsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(askPowersProvider), c = context.c;
    AppRow row(AskPower p) => AppRow(
      leading: TintIcon(powerIcon(p), color: on.contains(p) ? null : c.fgFaint),
      title: p.title,
      subtitle: Text(p.about),
      trailing: AppTag(on.contains(p) ? 'On' : 'Off', tone: on.contains(p) ? Tone.success : Tone.neutral),
      onTap: () => _switch(context, ref, p, !on.contains(p)),
    );
    Widget rule(IconData icon, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 16, color: c.accentText),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: context.t.body)),
        ],
      ),
    );
    return AppPage(
      title: 'Controls',
      subtitle: Text(on.isEmpty ? 'Ask only reads' : '${on.length} of ${AskPower.values.length} on'),
      narrow: true,
      children: [
        AppSection(
          title: 'In Coolify',
          padded: false,
          child: AppRows(children: [row(AskPower.apps), row(AskPower.settings)]),
        ),
        AppSection(
          title: 'On your servers, over SSH',
          actions: [
            AppButton(
              'Commands',
              onPressed: () {
                _commands(context);
                return null;
              },
            ),
          ],
          padded: false,
          child: AppRows(children: [row(AskPower.look), row(AskPower.lookAlone), row(AskPower.repair)]),
        ),
        AppSection(
          title: 'Always true',
          child: Column(
            children: [
              rule(
                LucideIcons.fingerprint,
                'Each change shows you exactly what happens, and needs your fingerprint or PIN.',
              ),
              rule(LucideIcons.listChecks, 'At most ${AskConversation.maxActions} changes for each question.'),
              rule(LucideIcons.squareTerminal, 'Only commands on the list. No pipes, no scripts and no free typing.'),
              rule(LucideIcons.eyeOff, 'What you left out can be neither read nor changed.'),
              rule(LucideIcons.octagonX, 'It can never delete an app, a database, a volume or a backup.'),
              rule(LucideIcons.history, 'An OK that you don\'t give within 10 minutes counts as no.'),
            ],
          ),
        ),
        AppSection(
          padded: false,
          child: AppRows(
            children: [
              AppRow(
                leading: const TintIcon(LucideIcons.listChecks),
                title: 'What Ask did',
                onTap: () => context.push(AskPaths.log),
              ),
            ],
          ),
        ),
        if (on.isNotEmpty)
          AppButton(
            'Turn everything off',
            icon: LucideIcons.power,
            kind: ButtonKind.danger,
            expand: true,
            onPressed: () => ref.read(askPowersProvider.notifier).allOff(),
          ),
        Text('A change here starts open chats over.', style: context.t.caption),
      ],
    );
  }

  Future<void> _switch(BuildContext context, WidgetRef ref, AskPower p, bool on) async {
    final powers = ref.read(askPowersProvider.notifier);
    if (on) {
      final ok = await confirmAction(
        context,
        title: 'Turn on "${p.title}"?',
        text: switch (p) {
          AskPower.apps =>
            'Claude can then propose to deploy, restart, start or stop your live apps, databases and services. '
                'Each time you see what happens, and nothing runs without your fingerprint or PIN.',
          AskPower.settings =>
            'Claude can then propose another memory or processor limit, or another health check. You see the old and '
                'the new value, and can edit it before you agree.',
          AskPower.look =>
            'Claude can then propose commands that only look, such as docker ps. You see and approve each one. '
                'What they print goes to Anthropic, after likely secrets are hidden.',
          AskPower.lookAlone =>
            'Commands that only look then run without asking you, up to 8 for each question. This also turns on '
                '"${AskPower.look.title}".',
          AskPower.repair =>
            'Claude can then propose to restart a container, or to clear unused image layers and old build files. '
                'Nothing runs without your fingerprint or PIN.',
        },
        button: 'Turn on',
      );
      if (ok == null) return;
    }
    if (await powers.set(p, on) && context.mounted) toast(context, '${p.title}: ${on ? 'on' : 'off'}');
  }

  void _commands(BuildContext context) => showAppSheet<void>(
    context,
    builder: (context) => SheetBody(
      title: 'Every allowed command',
      subtitle: 'Anything else is refused on this phone',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final changes in [false, true]) ...[
            Padding(
              padding: EdgeInsets.only(top: changes ? 12 : 0, bottom: 8),
              child: Text(changes ? 'These repair' : 'These only look', style: context.t.section),
            ),
            for (final f in commandForms)
              if (f.changes == changes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(f.example, style: context.t.code),
                      Text(f.about, style: context.t.caption),
                    ],
                  ),
                ),
          ],
        ],
      ),
    ),
  );
}
