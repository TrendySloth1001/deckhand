import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../ui/ui.dart';
import '../auth/app_lock.dart';
import 'old_keys.dart';
import 'ssh_commands.dart';

/// Says that servers may still let this phone in, and how to end that. Nothing when there is nothing to do.
class OldKeysSection extends ConsumerWidget {
  const OldKeysSection({super.key});

  /// Asks who is there first, because this also shows while signed out, when the app isn't locked.
  Future<void> _show(BuildContext context, WidgetRef ref) async {
    if (!await ref.read(appLockProvider.notifier).confirm('Show where the old SSH key is')) return;
    if (context.mounted) await showAppSheet<void>(context, builder: (_) => const _OldKeys());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final keys = ref.watch(oldKeysProvider).value ?? const [];
    if (keys.isEmpty) return const SizedBox.shrink();
    final count = {for (final k in keys) ...k.places}.length;
    return AppSection(
      title: 'Old SSH access',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            count == 1
                ? "A server may still allow an SSH key of this phone that isn't used there any more."
                : "$count servers may still allow an SSH key of this phone that isn't used there any more.",
            style: context.t.dim,
          ),
          const SizedBox(height: Gap.s),
          AppButton('How to remove it', icon: LucideIcons.keyRound, onPressed: () => _show(context, ref)),
        ],
      ),
    );
  }
}

class _OldKeys extends ConsumerWidget {
  const _OldKeys();

  Future<void> _forget(BuildContext context, WidgetRef ref) async {
    final done = await runAction(context, ref.read(oldKeysProvider.notifier).clear);
    if (done && context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final keys = ref.watch(oldKeysProvider).value ?? const [];
    return SheetBody(
      title: 'Remove old SSH access',
      buttons: [AppButton('Done, forget this', expand: true, onPressed: () => _forget(context, ref))],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final k in keys) ...[
            Text(
              'Run this on each of these servers, as the user shown. It leaves other keys alone.',
              style: context.t.dim,
            ),
            const SizedBox(height: 6),
            for (final p in k.places) Text(p, style: context.t.code),
            const SizedBox(height: 6),
            CodeView(removeKeyCommand(k.publicKey)),
            const SizedBox(height: Gap.m),
          ],
        ],
      ),
    );
  }
}
