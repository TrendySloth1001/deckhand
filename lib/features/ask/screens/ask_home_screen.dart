import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/history.dart';
import '../routes.dart';
import '../widgets/setup.dart';

/// Past questions, and the way to the settings.
class AskHomeScreen extends ConsumerWidget {
  const AskHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final past = ref.watch(askHistoryProvider).value ?? const <PastQuestion>[], ready = ref.watch(askReadyProvider);
    return AppPage(
      title: 'Ask',
      narrow: true,
      actions: [
        AppIconButton(LucideIcons.settings2, label: 'Ask settings', onPressed: () => context.push(AskPaths.settings)),
      ],
      children: [
        if (!ready) const AskSetup(),
        if (past.isEmpty)
          const AppSection(
            child: EmptyState(
              icon: LucideIcons.sparkles,
              title: 'No questions yet',
              text: 'Open an app, a database, a server or a deployment, and ask from there.',
            ),
          )
        else ...[
          AppSection(
            title: 'Past questions',
            subtitle: 'Kept only on this phone',
            padded: false,
            child: AppRows(
              children: [
                for (final q in past)
                  AppRow(
                    title: q.answer.title,
                    subtitle: Text('${q.subject.name} · ${q.question}\n${timeAgo(q.at)}'),
                    onTap: () => context.push(AskPaths.past, extra: q),
                  ),
              ],
            ),
          ),
          AppButton(
            'Delete all past questions',
            icon: LucideIcons.trash2,
            expand: true,
            onPressed: () async {
              final ok = await confirmAction(
                context,
                title: 'Delete all past questions?',
                text: "They are only on this phone, so they can't be brought back.",
                button: 'Delete',
                danger: true,
              );
              if (ok != null) await ref.read(askHistoryProvider.notifier).clear();
              return null;
            },
          ),
        ],
      ],
    );
  }
}
