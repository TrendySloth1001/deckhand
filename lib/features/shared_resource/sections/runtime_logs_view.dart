import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/api/api_client.dart';
import '../../../ui/ui.dart';
import '../data/log_look.dart';
import '../data/runtime_logs.dart';
import '../data/share_log.dart';
import '../resource_ref.dart';

/// Live container logs with search, line count, pause, wrap, copy and share.
class RuntimeLogsView extends ConsumerStatefulWidget {
  const RuntimeLogsView(this.resource, {super.key, this.subPath, this.containerName});
  final ResourceRef resource;

  /// For a part of a service, for example `applications/{uuid}`.
  final String? subPath;
  final String? containerName;
  @override
  ConsumerState<RuntimeLogsView> createState() => _RuntimeLogsViewState();
}

class _RuntimeLogsViewState extends ConsumerState<RuntimeLogsView> {
  final _menuKey = GlobalKey();
  String _query = '';
  String? _compose;
  int _count = 200;
  bool _paused = false, _wrap = true, _times = true;
  LogLevel? _least;
  LogSource? _source;
  List<String> _raw = const [];
  List<LogLine> _lines = const [];

  void _take(List<String> tail) {
    final raw = appendTail(_raw, tail);
    if (identical(raw, _raw)) return;
    // Lines that are already there keep their objects, so only new ones are parsed.
    final grew = raw.length > _raw.length && _raw.isNotEmpty && identical(raw[_raw.length - 1], _raw.last);
    _lines = [if (grew) ..._lines, for (final l in raw.skip(grew ? _raw.length : 0)) _parse(l)];
    _raw = raw;
  }

  static final _stamp = RegExp(r'^(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)(?:\.\d+)?Z? ?');
  static final _bad = RegExp(r'\b(ERROR|FATAL|CRITICAL|PANIC)\b|"level":"(error|fatal)"');
  static final _clock = DateFormat('HH:mm:ss');

  static LogLine _parse(String raw) {
    final m = _stamp.firstMatch(raw);
    final at = m == null ? null : DateTime.tryParse('${m[1]}Z');
    final text = m == null ? raw : raw.substring(m.end);
    return LogLine(text, time: at == null ? null : _clock.format(at.toLocal()), error: _bad.hasMatch(text));
  }

  String get _text {
    final q = _query.toLowerCase();
    return [
      for (final l in _lines)
        if (l.text.toLowerCase().contains(q) && (_least == null || (l.level?.index ?? -1) >= _least!.index))
          [if (_times) ?l.time, l.text].join('  '),
    ].join('\n');
  }

  Future<void> _share() async {
    final ok = await confirmAction(
      context,
      title: 'Share this log?',
      text: 'A log can contain personal data or secrets. Check it before you send it to anyone.',
      button: 'Share',
    );
    if (ok == null || !mounted) return;
    await runAction(context, () => shareLog(_text, name: '${widget.resource.uuid}.log', from: _menuKey.currentContext));
  }

  Future<void> _pickCount() async {
    final o = await pickOption<int>(
      context,
      title: 'Lines to load',
      selected: _count,
      options: const [
        Option(100, '100'),
        Option(200, '200'),
        Option(500, '500'),
        Option(1000, '1000'),
        Option(5000, '5000'),
      ],
    );
    if (o != null && mounted) setState(() => _count = o.value);
  }

  Future<void> _pickLevel() async {
    final o = await pickOption<LogLevel?>(
      context,
      title: 'Show',
      selected: _least,
      options: const [
        Option(null, 'Everything'),
        Option(LogLevel.warning, 'Warnings and errors'),
        Option(LogLevel.error, 'Only errors'),
      ],
    );
    if (o != null && mounted) setState(() => _least = o.value);
  }

  void _menu() => showActions(
    context,
    title: 'Logs',
    actions: [
      SheetAction('Lines: $_count', LucideIcons.list, _pickCount),
      ...textSizeActions(ref.read(logTextSizeProvider.notifier)),
      SheetAction(
        _wrap ? "Don't wrap lines" : 'Wrap lines',
        LucideIcons.wrapText,
        () => setState(() => _wrap = !_wrap),
      ),
      SheetAction(_times ? 'Hide times' : 'Show times', LucideIcons.clock, () => setState(() => _times = !_times)),
      if (_lines.isNotEmpty) ...[
        SheetAction('Copy', LucideIcons.copy, () => copyText(context, _text, what: 'Log copied')),
        SheetAction('Share', LucideIcons.share, _share),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final isApp = widget.resource.kind == ResourceKind.application;
    final services = isApp
        ? ref.watch(composeServicesProvider(widget.resource.uuid)).value ?? const <String>[]
        : const <String>[];
    final source = LogSource(
      widget.resource,
      subPath: widget.subPath,
      containerName: widget.containerName,
      composeService: _compose,
      lines: _count,
    );
    if (source != _source) {
      _source = source;
      _raw = const [];
      _lines = const [];
    }
    final provider = runtimeLogsProvider(source);
    final AsyncValue<List<String>>? value = _paused ? null : ref.watch(provider);
    if (value != null && value.hasValue && !value.hasError) _take(value.requireValue);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Gap.m, Gap.s, Gap.xs, Gap.s),
          child: Row(
            children: [
              Expanded(
                child: SearchField(hint: 'Search logs', onChanged: (v) => setState(() => _query = v.trim())),
              ),
              AppIconButton(
                LucideIcons.listFilter,
                label: 'Filter by level',
                color: _least == null ? null : context.c.accentText,
                onPressed: _pickLevel,
              ),
              AppIconButton(
                _paused ? LucideIcons.play : LucideIcons.pause,
                label: _paused ? 'Continue' : 'Pause',
                onPressed: () => setState(() => _paused = !_paused),
              ),
              const FullViewButton(),
              AppIconButton(LucideIcons.ellipsisVertical, key: _menuKey, label: 'Log options', onPressed: _menu),
            ],
          ),
        ),
        if (services.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.m, 0, Gap.m, Gap.s),
            child: AppSelect<String>(
              label: null,
              hint: 'First running container',
              value: _compose,
              options: [for (final s in services) Option(s, s)],
              onChanged: (v) => setState(() => _compose = v),
            ),
          ),
        Expanded(child: _content(value, () => ref.invalidate(provider))),
      ],
    );
  }

  Widget _content(AsyncValue<List<String>>? value, VoidCallback retry) {
    final error = value != null && value.hasError ? unwrapError(value.error!) : null;
    final log = LogView(
      lines: _lines,
      query: _query,
      wrap: _wrap,
      showTime: _times,
      least: _least,
      textSize: ref.watch(logTextSizeProvider),
      onTextSize: ref.read(logTextSizeProvider.notifier).set,
    );
    if (error == null && value != null && !value.hasValue && _lines.isEmpty) {
      return const SingleChildScrollView(padding: EdgeInsets.all(Gap.m), child: SkeletonList());
    }
    final down =
        error is ApiException &&
        (error.status == 400 ||
            error.kind == ApiErrorKind.notFound && error.message.toLowerCase().contains('container'));
    if (error != null && _lines.isEmpty) {
      final Widget said;
      if (error is ApiException && error.kind == ApiErrorKind.forbidden) {
        said = const EmptyState(
          icon: LucideIcons.lock,
          title: "This token can't read logs",
          text:
              'Logs can contain secrets, so Coolify only shows them to a token with the read:sensitive permission. '
              'Make one on the website under Keys & Tokens, and connect again with it.',
        );
      } else if (down) {
        said = const EmptyState(
          icon: LucideIcons.circleStop,
          title: 'Not running',
          text: 'There is no container to read logs from. They show up here as soon as it starts.',
        );
      } else {
        said = ErrorState(error, onRetry: retry);
      }
      return Center(child: SingleChildScrollView(child: said));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.m, 0, Gap.m, Gap.s),
            child: Callout(
              down
                  ? 'The container has stopped. These are its last lines.'
                  : '${errorText(error)} Trying again by itself.',
              tone: Tone.warning,
            ),
          ),
        // The key keeps the scroll position when the note above comes and goes.
        Expanded(key: const ValueKey('log'), child: log),
      ],
    );
  }
}
