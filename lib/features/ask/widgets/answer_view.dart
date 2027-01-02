import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../ui/ui.dart';
import '../data/answer.dart';

/// The cause, the proof and what to do. Nothing in it can be tapped to change something.
class AnswerView extends StatelessWidget {
  const AnswerView(this.answer, {super.key, this.footer});
  final AskAnswer answer;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final a = answer, t = context.t;
    final (label, tone) = switch (a.sureness) {
      Sureness.sure => ('Sure', Tone.success),
      Sureness.likely => ('Likely', Tone.accent),
      Sureness.unclear => ('Unclear', Tone.warning),
    };
    return AppSection(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppTag(label, tone: tone),
          const SizedBox(height: 8),
          SelectableText(a.title, style: t.title.copyWith(fontSize: 17)),
          const SizedBox(height: 6),
          SelectableText(a.cause, style: t.body),
          _heading(context, 'Evidence'),
          if (a.evidence.isEmpty)
            Text('It pointed at no line that proves this, so treat it as a guess.', style: t.dim)
          else
            for (final e in a.evidence) _EvidenceRow(e),
          if (a.steps.isNotEmpty) ...[
            _heading(context, 'What to do'),
            for (final (i, s) in a.steps.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${i + 1}.', style: t.body.copyWith(color: context.c.fgFaint)),
                    const SizedBox(width: 8),
                    Expanded(child: SelectableText(s, style: t.body)),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 8),
          Text(['Claude can be wrong. Check before you change anything.', ?footer].join('\n'), style: t.caption),
        ],
      ),
    );
  }

  Widget _heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Semantics(header: true, child: Text(text, style: context.t.section)),
  );
}

class _EvidenceRow extends StatelessWidget {
  const _EvidenceRow(this.e);
  final Evidence e;

  /// The line with what came before and after it, as Claude saw it.
  Future<void> _show(BuildContext page) => showAppSheet<void>(
    page,
    builder: (context) => SheetBody(
      title: e.source,
      subtitle: 'Line ${e.line}, without likely secrets',
      buttons: [
        if (e.route case final route?)
          AppButton(
            'Open the page',
            icon: LucideIcons.arrowRight,
            expand: true,
            onPressed: () {
              Navigator.of(context).pop();
              page.push(route);
              return null;
            },
          ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, l) in e.around.indexed)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: e.first + i == e.line ? context.c.accentText.withValues(alpha: 0.12) : null,
                borderRadius: context.look.round(Gap.radiusControl),
              ),
              child: Text('${e.first + i}  $l', style: context.t.code),
            ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.c, t = context.t;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        type: MaterialType.transparency,
        child: Semantics(
          button: true,
          child: InkWell(
            borderRadius: context.look.round(Gap.radiusControl),
            onTap: () => _show(context),
            child: Ink(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.control,
                border: Border.all(color: c.controlBorder),
                borderRadius: context.look.round(Gap.radiusControl),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(e.text, style: t.code),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(child: Text('${e.source}, line ${e.line}', style: t.caption)),
                      Icon(Icons.chevron_right, size: 16, color: c.fgFaint),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
