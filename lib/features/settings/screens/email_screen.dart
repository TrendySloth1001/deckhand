import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../ui/ui.dart';
import '../data/email.dart';
import '../data/instance.dart';

/// How this Coolify sends email. Only the root team's admins may see it.
class EmailScreen extends ConsumerWidget {
  const EmailScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppPage(
    title: 'Email',
    narrow: true,
    onRefresh: () => ref.refresh(instanceEmailProvider.future),
    children: [
      Text('Used for password resets, invitations, and teams without their own email settings.', style: context.t.dim),
      AsyncView(
        value: ref.watch(instanceEmailProvider),
        onRetry: () => ref.invalidate(instanceEmailProvider),
        data: (json) => EditableSection(
          title: 'Email delivery',
          subtitle: 'Editing needs a token with write:sensitive.',
          fields: emailFields(json, team: false),
          values: emailValues(json),
          onSave: (changes) async {
            await ref.read(instanceRepositoryProvider).updateEmail(emailChanges(json, changes));
            ref.invalidate(instanceEmailProvider);
          },
        ),
      ),
    ],
  );
}
