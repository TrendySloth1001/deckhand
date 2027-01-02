import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../ui/ui.dart';
import '../data/answer.dart';
import '../data/settings.dart';

/// The cause, the proof and what to do. Nothing in it can be tapped to change something.
class AnswerView extends StatelessWidget {
  const AnswerView(this.answer, {super.key, this.footer, this.cost});
  final AskAnswer answer;
  final String? footer;
  final double? cost;

  @override
  Widget build(BuildContext context) {
    final a = answer, t = context.t;
    final (label, tone) = switch (a.sureness) {
      Sureness.sure => ('Sure', Tone.success),
      Sureness.likely => ('Likely', Tone.accent),
      Sureness.unclear => ('Unclear', Tone.warning),
      Sureness.info => (null, Tone.neutral),
    };
    return AppSection(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label != null) ...[AppTag(label, tone: tone), const SizedBox(height: 8)],
          SelectableText(a.title, style: t.title.copyWith(fontSize: 17)),
          const SizedBox(height: 6),
          SelectableText(a.cause, style: t.body),
          if (a.figures.isNotEmpty) ...[const SizedBox(height: 14), for (final f in a.figures) _Bar(f)],
          if (a.evidence.isNotEmpty || a.sureness != Sureness.info) _heading(context, 'Evidence'),
          if (a.evidence.isEmpty && a.sureness != Sureness.info)
            Text('It pointed at no line that proves this, so treat it as a guess.', style: t.dim)
          else
            for (final e in a.evidence) _EvidenceRow(e),
          if (a.links.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final l in a.links)
                    AppButton(
                      'Open ${l.name}',
                      icon: LucideIcons.arrowUpRight,
                      onPressed: () {
                        context.push(l.route);
                        return null;
                      },
                    ),
                ],
              ),
            ),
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
          Row(
            children: [
              Expanded(
                child: Text(
                  [
                    'Claude can be wrong. Check before you change anything.',
                    ?footer,
                    if (cost != null) 'About ${dollars(cost!)}',
                  ].join(' '),
                  style: t.caption,
                ),
              ),
              AppIconButton(LucideIcons.copy, label: 'Copy the answer', size: 16, onPressed: () => _copy(context)),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _copy(BuildContext context) async {
    final a = answer;
    await Clipboard.setData(
      ClipboardData(
        text: [
          a.title,
          a.cause,
          for (final f in a.figures) '${f.label}: ${f.value}',
          for (final e in a.evidence) '> ${e.text}',
          for (final (i, s) in a.steps.indexed) '${i + 1}. $s',
        ].join('\n'),
      ),
    );
    if (context.mounted) toast(context, 'Copied');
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

class _Bar extends StatelessWidget {
  const _Bar(this.f);
  final Figure f;

  @override
  Widget build(BuildContext context) {
    final c = context.c, share = f.share;
    final color = (share ?? 0) >= 90
        ? Tone.error.of(c)
        : (share ?? 0) >= 75
        ? Tone.warning.of(c)
        : c.accentText;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(f.label, style: context.t.dim.copyWith(color: c.fg)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  f.value,
                  textAlign: TextAlign.end,
                  style: context.t.dim.copyWith(fontWeight: FontWeight.w600, color: c.fg),
                ),
              ),
            ],
          ),
          if (share != null)
            Padding(
              padding: const EdgeInsets.only(top: 5),
              child: LinearProgressIndicator(
                value: share / 100,
                minHeight: 6,
                color: color,
                backgroundColor: c.control,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ],
      ),
    );
  }
}
