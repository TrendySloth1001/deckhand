import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../ui/ui.dart';
import '../data/settings.dart';
import '../data/subject.dart';
import '../routes.dart';
import 'ask_mark.dart';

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
            leading: const AskMark(size: 32),
            title: subject.suggestions.first,
            subtitle: Text(short ? 'Claude reads the log and explains' : 'Claude reads the logs and explains it'),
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

/// The way into the general chat, on Home.
class AskBar extends StatelessWidget {
  const AskBar({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.c, round = context.look.round(Gap.radiusSheet);
    return Semantics(
      button: true,
      child: Material(
        color: c.card,
        shape: RoundedRectangleBorder(
          borderRadius: round,
          side: BorderSide(color: c.accentBorder),
        ),
        child: InkWell(
          borderRadius: round,
          onTap: () => context.push(AskPaths.home),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
            child: Row(
              children: [
                const AskMark(size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('Ask about your apps and servers', style: context.t.body.copyWith(color: c.fgDim)),
                ),
                Icon(LucideIcons.arrowRight, size: 16, color: c.accentText),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
