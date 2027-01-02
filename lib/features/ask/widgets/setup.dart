import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/app_lock.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/settings.dart';

/// Both parts of the setup are done for the Coolify in use.
final askReadyProvider = Provider.autoDispose<bool>(
  (ref) => ref.watch(askKeyProvider).value != null && ref.watch(leftOutProvider) != null,
);

Future<void> editKey(BuildContext context, WidgetRef ref) async {
  final has = ref.read(askKeyProvider).value != null;
  // Someone with an open phone shouldn't be able to send its logs to an account of their own.
  if (!await ref.read(appLockProvider.notifier).confirm('Change the Claude API key') || !context.mounted) return;
  final key = ref.read(askKeyProvider.notifier);
  await showFormSheet(
    context,
    title: has ? 'Replace the API key' : 'Add your API key',
    subtitle: 'Kept in the secure storage of this phone',
    fields: const [
      FieldSpec(
        'key',
        'Claude API key',
        kind: FieldKind.secret,
        required: true,
        hint: 'sk-ant-…',
        help:
            'Make one at platform.claude.com under API keys, and set a monthly spending limit there. '
            'It is billed apart from a Claude subscription.',
      ),
    ],
    saveLabel: 'Check and save',
    onSave: (v) => key.save('${v['key'] ?? ''}'),
  );
}

Future<void> removeKey(BuildContext context, WidgetRef ref) async {
  final ok = await confirmAction(
    context,
    title: 'Remove the API key?',
    text: 'Ask stops working on this phone. The key itself stays valid until you delete it in the Claude Console.',
    button: 'Remove',
    danger: true,
  );
  if (ok == null || !context.mounted) return;
  await runAction(context, ref.read(askKeyProvider.notifier).remove, done: 'Key removed');
}

Future<void> editLeftOut(BuildContext context, WidgetRef ref) async {
  final before = ref.read(leftOutProvider);
  // Taking something off this list lets its logs be sent, so the owner has to agree.
  if (before != null && !await ref.read(appLockProvider.notifier).confirm('Change what Ask may read')) return;
  if (!context.mounted) return;
  final List<ResourceItem> all;
  try {
    all = [...await ref.read(resourceItemsProvider.future)];
  } catch (e) {
    if (context.mounted) toast(context, errorText(e), tone: Tone.error);
    return;
  }
  if (!context.mounted) return;
  // What is left out, or looks like it should be, comes first.
  bool first(ResourceItem r) => before?.contains(r.uuid) ?? looksLikePayments(r.name);
  all.sort((a, b) => first(a) == first(b) ? a.name.toLowerCase().compareTo(b.name.toLowerCase()) : (first(a) ? -1 : 1));
  final save = ref.read(leftOutProvider.notifier).save;
  await showFormSheet(
    context,
    title: 'Leave out of Ask',
    subtitle: 'Turned on means: never read, never sent',
    fields: [for (final r in all) FieldSpec(r.uuid, r.name, kind: FieldKind.toggle, help: r.type)],
    initial: {for (final r in all) r.uuid: first(r)},
    changesOnly: false,
    onSave: (v) => save({
      for (final e in v.entries)
        if (e.value == true) e.key,
      // Something that isn't there at the moment stays left out.
      ...?before?.where((u) => all.every((r) => r.uuid != u)),
    }),
  );
}

class AskSetup extends ConsumerWidget {
  const AskSetup({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = ref.watch(askKeyProvider).value != null, out = ref.watch(leftOutProvider);
    Widget fact(IconData icon, String text, Color color) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: context.t.body)),
        ],
      ),
    );
    final yes = Tone.success.of(context.c), no = Tone.error.of(context.c);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Gap.m,
      children: [
        AppSection(
          title: 'What it can read',
          child: Column(
            children: [
              fact(LucideIcons.check, 'Logs and deployments', yes),
              fact(LucideIcons.check, 'Status, restarts, memory and disk', yes),
              fact(LucideIcons.check, 'Names of variables', yes),
            ],
          ),
        ),
        AppSection(
          title: 'What it never gets',
          child: Column(
            children: [
              fact(
                LucideIcons.x,
                'A way to change anything without your OK. Actions are off until you turn them on',
                no,
              ),
              fact(LucideIcons.x, 'Your tokens and the values of variables', no),
              fact(LucideIcons.x, 'Anything you leave out below', no),
            ],
          ),
        ),
        const Callout(
          'What it reads goes to Anthropic, the company behind Claude. Likely passwords, keys, emails and phone numbers '
          'are hidden on this phone first, but that can miss some. Opus 5.6 needs Anthropic to keep the text for 30 days.',
          title: 'Good to know',
          tone: Tone.warning,
        ),
        AppSection(
          title: 'Two steps',
          padded: false,
          child: AppRows(
            children: [
              AppRow(
                leading: RowIcon(key ? LucideIcons.check : LucideIcons.keyRound, color: key ? yes : null),
                title: key ? 'API key added' : 'Add your Claude API key',
                subtitle: const Text('Each question is billed to your own Claude account'),
                onTap: () => editKey(context, ref),
              ),
              AppRow(
                leading: RowIcon(out != null ? LucideIcons.check : LucideIcons.ban, color: out != null ? yes : null),
                title: out == null ? 'Choose what to leave out' : 'Left out: ${out.length}',
                subtitle: const Text('Such as a payment gateway and its database'),
                onTap: () => editLeftOut(context, ref),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
