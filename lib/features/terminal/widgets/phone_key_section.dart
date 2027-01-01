import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/app_lock.dart';
import '../../../core/ssh/old_keys.dart';
import '../../../core/ssh/phone_key.dart';
import '../../../core/ssh/ssh_commands.dart';
import '../../../ui/ui.dart';

/// The public half of the phone's key, which is fine to show. Makes the key the first time.
final phonePublicKeyProvider = FutureProvider.autoDispose<String>(
  (ref) async => (await ref.watch(phoneKeysProvider).loadOrCreate()).publicKey,
);

class PhoneKeySection extends ConsumerWidget {
  const PhoneKeySection({super.key, required this.user});
  final String user;

  Future<void> _replace(BuildContext context, WidgetRef ref) async {
    final old = ref.read(oldKeysProvider.notifier);
    final places = await old.placesOf();
    if (!context.mounted) return;
    final sure = await confirmAction(
      context,
      title: 'Make a new key?',
      text: places.isEmpty
          ? 'If you have already allowed the current key on a server, allow the new one there too.'
          : 'Terminals and live usage stop until you allow the new key on: ${places.join(', ')}. '
                'The old key stays on those servers until you remove it. Deckhand shows how.',
      button: 'Make a new key',
      danger: true,
    );
    if (sure == null || !await ref.read(appLockProvider.notifier).confirm('Make a new SSH key')) return;
    if (context.mounted) await runAction(context, old.replace, done: 'New key made');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppSection(
    title: "This phone's key",
    subtitle: 'Made on this phone. The private half never leaves it.',
    actions: [AppButton('Replace', onPressed: () => _replace(context, ref))],
    child: AsyncView(
      value: ref.watch(phonePublicKeyProvider),
      onRetry: () => ref.invalidate(phonePublicKeyProvider),
      loading: const SkeletonList(rows: 1),
      data: (key) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Public key', style: context.t.caption),
          const SizedBox(height: 4),
          CodeView(key),
          const SizedBox(height: 12),
          Text(
            "Run this command on the server as $user to let this phone in. You can use the terminal on Coolify's website. "
            'It adds the key to ~/.ssh/authorized_keys, and running it twice does no harm.',
            style: context.t.dim,
          ),
          const SizedBox(height: 6),
          CodeView(allowKeyCommand(key)),
        ],
      ),
    ),
  );
}

/// For when the app itself can't reach the server any more.
class RemoveByHandSection extends ConsumerWidget {
  const RemoveByHandSection({super.key, required this.user});
  final String user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = ref.watch(phonePublicKeyProvider).value;
    if (key == null) return const SizedBox.shrink();
    return AppSection(
      title: 'Remove access by hand',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            "Run this on the server as $user to shut this phone out. It leaves other keys alone.",
            style: context.t.dim,
          ),
          const SizedBox(height: 6),
          CodeView(removeKeyCommand(key)),
        ],
      ),
    );
  }
}
