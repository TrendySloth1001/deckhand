import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/conversation.dart';
import '../data/settings.dart';
import 'ask_mark.dart';
import 'look.dart';

class QuestionBubble extends StatelessWidget {
  const QuestionBubble(this.turn, {super.key});
  final AskTurn turn;

  @override
  Widget build(BuildContext context) {
    final c = context.c, r = Radius.circular(context.look.round(Gap.radiusSheet).topLeft.x);
    return Padding(
      padding: const EdgeInsets.only(left: 44),
      child: Align(
        alignment: Alignment.centerRight,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: c.accentTint,
            border: Border.all(color: c.accentBorder),
            borderRadius: BorderRadius.only(topLeft: r, topRight: r, bottomLeft: r, bottomRight: r / 4),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (turn.about != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.atSign, size: 12, color: c.accentText),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(turn.about!, style: context.t.caption.copyWith(color: c.accentText)),
                      ),
                    ],
                  ),
                ),
              Text(turn.question, style: context.t.body),
            ],
          ),
        ),
      ),
    );
  }
}

/// What was read. One line once the answer is there, and everything on a tap.
class ReadSteps extends StatefulWidget {
  const ReadSteps(this.steps, {super.key, required this.open, this.hidden = 0});
  final List<AskStep> steps;
  final bool open;
  final int hidden;
  @override
  State<ReadSteps> createState() => _ReadStepsState();
}

class _ReadStepsState extends State<ReadSteps> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final c = context.c, t = context.t, open = widget.open || _all;
    final failed = widget.steps.where((s) => s.state == CheckState.failed).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!widget.open)
          Semantics(
            button: true,
            expanded: _all,
            child: InkWell(
              borderRadius: context.look.round(Gap.radiusControl),
              onTap: () => setState(() => _all = !_all),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        [
                          'Read ${count(widget.steps.length - failed, 'thing')}',
                          if (failed > 0) '$failed not possible',
                          if (widget.hidden > 0) '${widget.hidden} hidden',
                        ].join(' · '),
                        style: t.caption,
                      ),
                    ),
                    Icon(_all ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 14, color: c.fgFaint),
                  ],
                ),
              ),
            ),
          ),
        if (open) ...[
          for (final (i, s) in widget.steps.indexed)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    children: [
                      TintIcon(
                        checkIcon(s.name),
                        size: 26,
                        color: s.state == CheckState.failed ? Tone.warning.of(c) : null,
                      ),
                      // The line that ties the steps together.
                      if (i < widget.steps.length - 1) Expanded(child: Container(width: 1.5, color: c.controlBorder)),
                    ],
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 3, bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.title, style: t.dim.copyWith(color: c.fg)),
                          if (s.problem != null) Text(s.problem!, style: t.caption),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: switch (s.state) {
                      CheckState.running => SizedBox.square(
                        dimension: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: c.accentText),
                      ),
                      CheckState.done => Icon(LucideIcons.check, size: 15, color: Tone.success.of(c)),
                      CheckState.failed => Icon(LucideIcons.circleSlash, size: 15, color: Tone.warning.of(c)),
                    },
                  ),
                ],
              ),
            ),
          if (widget.hidden > 0)
            Row(
              children: [
                SizedBox(width: 26, child: Icon(LucideIcons.eyeOff, size: 14, color: c.fgFaint)),
                const SizedBox(width: 10),
                Expanded(child: Text('Likely secrets and personal details hidden: ${widget.hidden}', style: t.caption)),
              ],
            ),
        ],
      ],
    );
  }
}

/// Something that Claude wants to do, with the exact command or value, and the buttons to decide.
class ProposalCard extends StatelessWidget {
  const ProposalCard(this.item, {super.key, required this.chat});
  final AskProposal item;
  final AskConversation chat;

  @override
  Widget build(BuildContext context) {
    final c = context.c, t = context.t, p = item.plan, waiting = item.state == ProposalState.waiting;
    final tone = p.danger ? Tone.error : (p.changes ? Tone.warning : Tone.accent), color = tone.of(c);
    final (label, labelTone) = switch (item.state) {
      ProposalState.waiting => (p.changes ? 'Needs your OK' : 'Only looks', tone),
      ProposalState.running => ('Working', Tone.accent),
      ProposalState.done => (p.power == AskPower.apps ? 'Sent' : 'Done', Tone.success),
      ProposalState.failed => ("Didn't work", Tone.error),
      ProposalState.declined => ('Not done', Tone.neutral),
    };
    return Container(
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(color: waiting ? color.withValues(alpha: 0.55) : c.cardBorder, width: waiting ? 1.5 : 1),
        borderRadius: context.look.round(Gap.radiusCard),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TintIcon(planIcon(p), size: 36, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.command == null ? '${p.verb} ${p.target}' : 'Run on ${p.target}', style: t.title),
                    const SizedBox(height: 2),
                    Text(p.effect, style: t.dim),
                    const SizedBox(height: 6),
                    AppTag(label, tone: labelTone),
                  ],
                ),
              ),
            ],
          ),
          if (p.command != null || p.value != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.control,
                border: Border.all(color: c.controlBorder),
                borderRadius: context.look.round(Gap.radiusControl),
              ),
              child: p.command != null
                  ? Text(p.command!, style: t.code)
                  : Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(p.before!, style: t.code.copyWith(color: c.fgFaint)),
                        Icon(LucideIcons.arrowRight, size: 14, color: c.fgFaint),
                        Text(p.value!, style: t.code.copyWith(fontWeight: FontWeight.w600)),
                      ],
                    ),
            ),
          ],
          if (waiting && p.reason.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text("Claude's reason: ${p.reason}", style: t.caption),
          ],
          if (item.problem != null) ...[
            const SizedBox(height: 8),
            Text(item.problem!, style: t.dim.copyWith(color: Tone.error.of(c))),
          ],
          if (item.state == ProposalState.running) ...[
            const SizedBox(height: 12),
            LinearProgressIndicator(
              minHeight: 3,
              color: c.accentText,
              backgroundColor: c.control,
              borderRadius: BorderRadius.circular(2),
            ),
          ],
          if (waiting) ...[
            const SizedBox(height: 12),
            AppButton(
              p.command != null ? 'Run it' : p.verb,
              icon: p.changes ? LucideIcons.fingerprint : LucideIcons.play,
              kind: p.danger ? ButtonKind.danger : ButtonKind.primary,
              expand: true,
              onPressed: () => chat.approve(item.id),
            ),
            const SizedBox(height: 8),
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: AppButton(
                    "Don't",
                    expand: true,
                    onPressed: () {
                      chat.decline(item.id);
                      return null;
                    },
                  ),
                ),
                if (p.edit != null)
                  Expanded(
                    child: AppButton('Edit', icon: LucideIcons.pencil, expand: true, onPressed: () => _edit(context)),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _edit(BuildContext context) => showFormSheet(
    context,
    title: item.plan.command != null ? 'Edit the command' : 'Edit the value',
    subtitle: 'The same rules apply, and it still waits for your OK',
    fields: [
      FieldSpec(
        'text',
        item.plan.command != null ? 'Command' : item.plan.target,
        required: true,
        help: item.plan.command != null ? 'Ask, Controls shows every command that is allowed.' : null,
      ),
    ],
    initial: {'text': item.plan.editable},
    saveLabel: 'Use this',
    onSave: (v) => chat.edit(item.id, '${v['text'] ?? item.plan.editable}'),
  );
}

/// A question of Claude, with answers to tap. The box below takes any other answer.
class PromptCard extends StatelessWidget {
  const PromptCard(this.item, {super.key, required this.onReply});
  final AskPrompt item;
  final ValueChanged<String> onReply;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(item.question, style: context.t.body.copyWith(fontWeight: FontWeight.w500)),
      if (item.open) ...[
        const SizedBox(height: 8),
        Choices(item.options, onTap: onReply),
        const SizedBox(height: 4),
        Text('Or type your own answer below.', style: context.t.caption),
      ] else
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(item.answer == null ? 'Not answered' : 'You: ${item.answer}', style: context.t.dim),
        ),
    ],
  );
}

/// Short texts to tap, such as answers and next questions.
class Choices extends StatelessWidget {
  const Choices(this.texts, {super.key, required this.onTap});
  final List<String> texts;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c, round = context.look.round(Gap.radiusSheet);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final x in texts)
          Semantics(
            button: true,
            child: Material(
              color: c.card,
              shape: RoundedRectangleBorder(
                borderRadius: round,
                side: BorderSide(color: c.accentBorder),
              ),
              child: InkWell(
                borderRadius: round,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onTap(x);
                },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: Gap.touch),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Text(
                      x,
                      style: context.t.dim.copyWith(color: c.accentText, fontWeight: FontWeight.w500),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Everything from Claude stands beside the mark.
class FromClaude extends StatelessWidget {
  const FromClaude({super.key, required this.child, this.busy = false});
  final Widget child;
  final bool busy;

  @override
  Widget build(BuildContext context) => context.largeText
      // Large text needs the whole width.
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: AskMark(busy: busy),
            ),
            const SizedBox(height: 8),
            child,
          ],
        )
      : Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AskMark(busy: busy),
            const SizedBox(width: 10),
            Expanded(child: child),
          ],
        );
}
