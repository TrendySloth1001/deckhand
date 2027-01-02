import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/claude.dart';
import '../data/conversation.dart';
import '../data/settings.dart';
import '../data/subject.dart';
import '../routes.dart';
import '../widgets/answer_view.dart';
import '../widgets/ask_mark.dart';
import '../widgets/chat_items.dart';
import '../widgets/composer.dart';
import '../widgets/setup.dart';

/// The chat, about one thing or about everything.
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
  ({String name, String uuid})? _about;

  AskConversation get _chat => ref.read(askProvider(widget.subject).notifier);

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
    // While Claude waits for an answer, this is that answer.
    final open = ref.read(askProvider(widget.subject)).lastOrNull;
    if (open != null && open.running) {
      _chat.reply(q);
      return;
    }
    final about = _about;
    setState(() => _about = null);
    _chat.ask(q, about: about);
  }

  Future<void> _point() async {
    final out = ref.read(leftOutProvider) ?? const {};
    final List<ResourceItem> all;
    try {
      all = await ref.read(resourceItemsProvider.future);
    } catch (e) {
      if (mounted) toast(context, errorText(e), tone: Tone.error);
      return;
    }
    if (!mounted) return;
    final options = [
      for (final r in all)
        if (!out.contains(r.uuid)) Option(r.uuid, r.name, help: '${r.type} · ${r.status.label}'),
    ];
    final picked = await pickOption(context, title: 'Ask about', options: options);
    if (picked == null || !mounted) return;
    setState(() => _about = (name: picked.label, uuid: picked.value));
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || !_scroll.hasClients) return;
    _scroll.animateTo(
      _scroll.position.maxScrollExtent,
      duration: MediaQuery.disableAnimationsOf(context)
          ? const Duration(milliseconds: 1)
          : const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  });

  @override
  Widget build(BuildContext context) {
    final s = widget.subject, turns = ref.watch(askProvider(s)), ready = ref.watch(askReadyProvider);
    final key = ref.watch(askKeyProvider), last = turns.lastOrNull, running = last?.running ?? false;
    final prompt = running
        ? switch (last!.items.lastOrNull) {
            final AskPrompt p when p.open => p,
            _ => null,
          }
        : null;
    ref.listen(askProvider(s), (before, now) {
      // The newest is at the end. Once the answer is there, reading starts at its beginning.
      final t = now.lastOrNull;
      if (t != null && (t.running || t.error != null) && (now.length > 1 || t.waiting)) _toEnd();
    });
    final all = s.kind == SubjectKind.everything;
    return AppPage(
      title: 'Ask',
      subtitle: all ? null : Text('About the ${s.kind.word} ${s.name}'),
      actions: [
        if (turns.isNotEmpty) AppIconButton(LucideIcons.squarePen, label: 'New chat', onPressed: () => _chat.clear()),
        if (all)
          AppIconButton(LucideIcons.history, label: 'Past questions', onPressed: () => context.push(AskPaths.history)),
        AppIconButton(
          LucideIcons.slidersHorizontal,
          label: 'Controls and settings',
          onPressed: () => context.push(AskPaths.settings),
        ),
      ],
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
                  children: [
                    if (key.isLoading && !key.hasValue)
                      const SkeletonList()
                    else if (!ready)
                      const AskSetup()
                    else if (turns.isEmpty)
                      _Start(s, _ask),
                    if (ready)
                      for (final (i, t) in turns.indexed) ...[
                        if (i > 0) const SizedBox(height: 28),
                        _Turn(t, chat: _chat, last: i == turns.length - 1, onAsk: _ask),
                      ],
                  ],
                ),
              ),
              if (ready)
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                    child: Composer(
                      controller: _text,
                      hint: prompt != null ? 'Your answer' : (turns.isEmpty ? 'Ask anything' : 'Ask a follow-up'),
                      acts: ref.watch(askPowersProvider).isNotEmpty,
                      running: running,
                      waiting: last?.waiting ?? false,
                      canType: !running || prompt != null,
                      onSend: () => _ask(_text.text),
                      onStop: () => _chat.stop(),
                      onControls: () => context.push(AskPaths.controls),
                      onPoint: all && !running ? _point : null,
                      about: _about?.name,
                      onForget: () => setState(() => _about = null),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Start extends StatelessWidget {
  const _Start(this.subject, this.onAsk);
  final AskSubject subject;
  final ValueChanged<String> onAsk;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 20),
      const Center(child: AskMark(size: 64)),
      const SizedBox(height: 16),
      Text('What do you want to know?', textAlign: TextAlign.center, style: context.t.page),
      const SizedBox(height: 6),
      Text(
        subject.kind == SubjectKind.everything
            ? 'About your apps, databases and servers'
            : 'About the ${subject.kind.word} ${subject.name}',
        textAlign: TextAlign.center,
        style: context.t.dim,
      ),
      const SizedBox(height: 24),
      for (final q in subject.suggestions)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: StarterCard(q, onTap: () => onAsk(q)),
        ),
      const SizedBox(height: 4),
      Text('Each question is billed to your Claude account.', textAlign: TextAlign.center, style: context.t.caption),
    ],
  );
}

class _Turn extends StatelessWidget {
  const _Turn(this.turn, {required this.chat, required this.last, required this.onAsk});
  final AskTurn turn;
  final AskConversation chat;
  final bool last;
  final ValueChanged<String> onAsk;

  /// Steps that follow each other stand together.
  List<Widget> _items() {
    final out = <Widget>[];
    var steps = <AskStep>[];
    void flush() {
      if (steps.isEmpty) return;
      // What was hidden is counted for the whole question, so it is told once.
      final first = !out.any((w) => w is ReadSteps);
      out.add(ReadSteps(steps, key: ValueKey(steps.first.id), open: turn.running, hidden: first ? turn.hidden : 0));
      steps = [];
    }

    for (final i in turn.items) {
      switch (i) {
        case AskStep():
          steps.add(i);
        case AskProposal():
          flush();
          out.add(ProposalCard(i, key: ValueKey(i.id), chat: chat));
        case AskPrompt():
          flush();
          out.add(PromptCard(i, key: ValueKey(i.id), onReply: chat.reply));
      }
    }
    flush();
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final t = turn;
    final reading = t.items.any((i) => i is AskStep && i.state == CheckState.running);
    final acting = t.items.any((i) => i is AskProposal && i.state == ProposalState.running);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        QuestionBubble(t),
        FromClaude(
          busy: t.running && !t.waiting,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              if (t.running)
                Semantics(
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      t.waiting
                          ? 'Waiting for you'
                          : acting
                          ? 'Doing it'
                          : reading
                          ? 'Checking'
                          : t.items.isEmpty
                          ? 'Deciding what to read'
                          : 'Thinking',
                      style: context.t.dim.copyWith(fontWeight: FontWeight.w500),
                    ),
                  ),
                ),
              ..._items(),
              if (t.answer case final a?) ...[
                AnswerView(a, cost: t.cost),
                if (last && a.next.isNotEmpty) Choices(a.next, onTap: onAsk),
              ],
              if (t.error case final e?) _Problem(e, last ? () => onAsk(t.question) : null),
            ],
          ),
        ),
      ],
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
