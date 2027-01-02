import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../ui/ui.dart';
import '../data/claude.dart';
import '../data/conversation.dart';
import '../data/settings.dart';
import '../data/subject.dart';
import '../routes.dart';
import '../widgets/answer_view.dart';
import '../widgets/setup.dart';

/// Questions about one thing, with room for more after each answer.
class AskScreen extends ConsumerStatefulWidget {
  const AskScreen(this.subject, {super.key, this.question});
  final AskSubject subject;

  /// Asked right away when everything is set up. Otherwise it waits in the box.
  final String? question;
  @override
  ConsumerState<AskScreen> createState() => _AskScreenState();
}

class _AskScreenState extends ConsumerState<AskScreen> {
  final _text = TextEditingController(), _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _begin());
  }

  Future<void> _begin() async {
    final q = widget.question;
    if (q == null) return;
    await ref.read(askKeyProvider.future).catchError((_) => null);
    if (!mounted) return;
    if (ref.read(askReadyProvider) && ref.read(askProvider(widget.subject)).isEmpty) {
      _ask(q);
    } else {
      _text.text = q;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _ask(String q) {
    if (q.trim().isEmpty) return;
    FocusScope.of(context).unfocus();
    _text.clear();
    ref.read(askProvider(widget.subject).notifier).ask(q);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.subject, turns = ref.watch(askProvider(s)), ready = ref.watch(askReadyProvider);
    final key = ref.watch(askKeyProvider), running = turns.lastOrNull?.running ?? false;
    ref.listen(askProvider(s), (_, _) {
      // The newest is at the end. Someone who scrolled up to read is left alone once the answer is there.
      if (!running) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients && ref.read(askProvider(s)).length > 1) {
          _scroll.animateTo(
            _scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
        }
      });
    });
    return AppPage(
      title: 'Ask',
      subtitle: Text('About the ${s.kind.word} ${s.name}'),
      actions: [
        AppIconButton(LucideIcons.settings2, label: 'Ask settings', onPressed: () => context.push(AskPaths.settings)),
      ],
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.all(12),
                  children: [
                    if (key.isLoading && !key.hasValue)
                      const SkeletonList()
                    else if (!ready)
                      const AskSetup()
                    else if (turns.isEmpty)
                      _Start(s, _ask),
                    if (ready)
                      for (final (i, t) in turns.indexed) ...[
                        if (i > 0) const SizedBox(height: 20),
                        _Turn(t, onRetry: i == turns.length - 1 ? () => _ask(t.question) : null),
                      ],
                  ],
                ),
              ),
              if (ready) _input(running),
            ],
          ),
        ),
      ),
    );
  }

  Widget _input(bool running) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
      child: running
          ? AppButton(
              'Stop',
              icon: LucideIcons.square,
              expand: true,
              onPressed: () {
                ref.read(askProvider(widget.subject).notifier).stop();
                return null;
              },
            )
          : AppTextField(
              label: null,
              controller: _text,
              hint: ref.read(askProvider(widget.subject)).isEmpty ? 'Ask a question' : 'Ask a follow-up',
              action: TextInputAction.send,
              onSubmitted: _ask,
              suffix: AppIconButton(
                LucideIcons.arrowUp,
                label: 'Send',
                color: context.c.accentText,
                onPressed: () => _ask(_text.text),
              ),
            ),
    ),
  );
}

class _Start extends StatelessWidget {
  const _Start(this.subject, this.onAsk);
  final AskSubject subject;
  final ValueChanged<String> onAsk;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Gap.m,
    children: [
      AppSection(
        title: 'You could ask',
        padded: false,
        child: AppRows(
          children: [
            for (final q in subject.suggestions)
              AppRow(leading: const RowIcon(LucideIcons.sparkles), title: q, onTap: () => onAsk(q)),
          ],
        ),
      ),
      Text('It only reads. Each question is billed to your Claude account.', style: context.t.caption),
    ],
  );
}

class _Turn extends StatelessWidget {
  const _Turn(this.turn, {this.onRetry});
  final AskTurn turn;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final t = turn, c = context.c;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Gap.m,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: FractionallySizedBox(
            widthFactor: 0.88,
            alignment: Alignment.centerRight,
            child: Align(
              alignment: Alignment.centerRight,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                decoration: BoxDecoration(
                  color: c.control,
                  border: Border.all(color: c.controlBorder),
                  borderRadius: context.look.round(Gap.radiusCard),
                ),
                child: Text(t.question, style: context.t.body.copyWith(fontWeight: FontWeight.w500)),
              ),
            ),
          ),
        ),
        if (t.running || t.steps.isNotEmpty) _Steps(t),
        if (t.answer case final a?) AnswerView(a, footer: 'About ${dollars(t.cost)}'),
        if (t.error case final e?) _Problem(e, onRetry),
      ],
    );
  }
}

/// What is being read, as it happens.
class _Steps extends StatelessWidget {
  const _Steps(this.turn);
  final AskTurn turn;

  @override
  Widget build(BuildContext context) {
    final c = context.c, t = context.t;
    final thinking = turn.running && turn.steps.every((s) => s.state != CheckState.running);
    Widget row(Widget icon, String text, {String? below}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: SizedBox.square(dimension: 16, child: icon),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: t.dim.copyWith(color: c.fg)),
                if (below != null) Text(below, style: t.caption),
              ],
            ),
          ),
        ],
      ),
    );
    final spinner = CircularProgressIndicator(strokeWidth: 2, color: c.accentText);
    return Semantics(
      liveRegion: turn.running,
      child: AppSection(
        title: turn.running ? 'Checking' : 'What it read',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final s in turn.steps)
              row(
                switch (s.state) {
                  CheckState.running => spinner,
                  CheckState.done => Icon(LucideIcons.check, size: 16, color: Tone.success.of(c)),
                  CheckState.failed => Icon(LucideIcons.circleSlash, size: 16, color: Tone.warning.of(c)),
                },
                s.title,
                below: s.problem,
              ),
            if (thinking) row(spinner, turn.steps.isEmpty ? 'Deciding what to read' : 'Thinking'),
            if (turn.hidden > 0)
              row(
                Icon(LucideIcons.eyeOff, size: 16, color: c.fgFaint),
                'Likely secrets and personal details hidden: ${turn.hidden}',
              ),
          ],
        ),
      ),
    );
  }
}

class _Problem extends StatelessWidget {
  const _Problem(this.error, this.onRetry);
  final ClaudeException error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final settings =
        error.kind == ClaudeErrorKind.key || error.kind == ClaudeErrorKind.limit && error.message.contains('your own');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Callout(error.message, tone: error.kind == ClaudeErrorKind.stopped ? Tone.neutral : Tone.warning),
        if (onRetry != null)
          AppButton(
            'Ask again',
            icon: LucideIcons.refreshCw,
            expand: true,
            onPressed: () {
              onRetry!();
              return null;
            },
          ),
        if (settings)
          AppButton(
            'Open Ask settings',
            expand: true,
            onPressed: () {
              context.push(AskPaths.settings);
              return null;
            },
          ),
      ],
    );
  }
}
