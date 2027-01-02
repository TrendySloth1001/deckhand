import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/history.dart';
import '../data/settings.dart';
import '../widgets/answer_view.dart';
import '../widgets/ask_card.dart';

class PastQuestionScreen extends ConsumerWidget {
  const PastQuestionScreen(this.past, {super.key});
  final PastQuestion past;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AppPage(
    title: past.question,
    subtitle: Text('${past.subject.name} · ${timeAgo(past.at)}'),
    narrow: true,
    actions: [
      AppIconButton(
        LucideIcons.trash2,
        label: 'Delete this question',
        onPressed: () async {
          final ok = await confirmAction(
            context,
            title: 'Delete this question?',
            text: "It is only on this phone, so it can't be brought back.",
            button: 'Delete',
            danger: true,
          );
          if (ok == null) return;
          await ref.read(askHistoryProvider.notifier).remove(past);
          if (context.mounted) context.pop();
        },
      ),
    ],
    children: [
      AnswerView(past.answer, footer: 'From ${dateTime(past.at)}, ${past.model}, about ${dollars(past.cost)}'),
      AppButton(
        'Ask again',
        icon: LucideIcons.sparkles,
        expand: true,
        onPressed: () {
          openAsk(context, past.subject, question: past.question);
          return null;
        },
      ),
    ],
  );
}
