import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/history.dart';
import '../routes.dart';

/// What was asked before.
class AskHistoryScreen extends ConsumerWidget {
  const AskHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final past = ref.watch(askHistoryProvider).value ?? const <PastQuestion>[];
    return AppPage(
      title: 'Past questions',
      narrow: true,
      children: [
        if (past.isEmpty)
          const AppSection(
            child: EmptyState(
              icon: LucideIcons.messagesSquare,
              title: 'No questions yet',
              text: 'Your answers are kept here.',
            ),
          )
        else ...[
          AppSection(
            title: 'Newest first',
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
