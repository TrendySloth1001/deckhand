import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../ui/ui.dart';
import '../data/settings.dart';
import '../data/subject.dart';
import '../routes.dart';

/// The way into Ask from a page. Not there for something that is left out.
class AskCard extends ConsumerWidget {
  const AskCard(this.subject, {super.key, this.short = false});
  final AskSubject subject;

  /// One row, where room is scarce.
  final bool short;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(leftOutProvider)?.contains(subject.resourceUuid) ?? false) return const SizedBox.shrink();
    return AppSection(
      padded: false,
      child: AppRows(
        children: [
          AppRow(
            leading: RowIcon(LucideIcons.sparkles, color: context.c.accentText),
            title: subject.suggestions.first,
            subtitle: Text(
              short ? 'Claude reads the log and explains' : 'Claude reads the logs and explains. It changes nothing.',
            ),
            onTap: () => openAsk(context, subject, question: subject.suggestions.first),
          ),
          if (!short)
            AppRow(
              leading: const RowIcon(LucideIcons.messageCircleQuestionMark),
              title: 'Ask something else',
              onTap: () => openAsk(context, subject),
            ),
        ],
      ),
    );
  }
}

void openAsk(BuildContext context, AskSubject subject, {String? question}) =>
    context.push(AskPaths.about, extra: (subject: subject, question: question));
