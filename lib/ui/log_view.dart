import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_colors.dart';
import 'buttons.dart';
import 'code_view.dart';
import 'full_view.dart';
import 'log_text.dart';
import 'sheets.dart';

class LogLine {
  LogLine(this.text, {this.time, this.error = false, this.command = false});
  final String text;
  final String? time;
  final bool error;

  /// A command that was run, shown brighter than its output.
  final bool command;

  /// Worked out once, and only for lines that are looked at.
  late final LogText shown = command ? LogText(text, null) : LogText.parse(text);
  LogLevel? get level => error ? LogLevel.error : shown.level;

  bool _same(LogLine o) => text == o.text && time == o.time;
}

/// Log lines, spaced to be read on a phone. Opens at the newest line and follows new ones until you scroll up.
///
/// The list is built from its end: position 0 is the newest line. So a log of any length opens at once,
/// where a list built from the start would first have to measure every line above it.
class LogView extends StatefulWidget {
  const LogView({
    super.key,
    required this.lines,
    this.query = '',
    this.wrap = true,
    this.showTime = true,
    this.emptyText = 'No log lines yet.',
    this.least,
    this.textSize = defaultTextSize,
    this.onTextSize,
  });
  static const defaultTextSize = 12.5, smallest = 8.0, largest = 24.0;

  final List<LogLine> lines;

  /// Keeps only lines that contain this.
  final String query;
  final bool wrap;
  final bool showTime;
  final String emptyText;

  /// Keeps only lines of at least this level.
  final LogLevel? least;
  final double textSize;

  /// Called while two fingers change the size.
  final ValueChanged<double>? onTextSize;

  @override
  State<LogView> createState() => _LogViewState();
}

class _LogViewState extends State<LogView> {
  late ScrollController _scroll = _controller();
  bool _atEnd = true;

  /// The lines as they were when someone scrolled up. New ones wait, so the text being read stays still.
  List<LogLine>? _held;

  ScrollController _controller() => ScrollController(keepScrollOffset: false)..addListener(_onScroll);

  void _onScroll() {
    final end = _scroll.offset <= 40;
    if (end == _atEnd) return;
    setState(() {
      _atEnd = end;
      if (end) _held = null;
    });
  }

  @override
  void didUpdateWidget(LogView old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query || old.least != widget.least) return _newest();
    if (_atEnd || identical(old.lines, widget.lines)) return;
    final reading = _held ?? old.lines;
    if (reading.isEmpty || widget.lines.isEmpty) return _newest();
    _held = _continues(reading, widget.lines) ? reading : null;
  }

  /// Starts a new list at its end. Scrolling there would build every line on the way.
  void _newest() {
    final old = _scroll;
    _scroll = _controller();
    _atEnd = true;
    _held = null;
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, q = widget.query.toLowerCase(), least = widget.least;
    final all = _held ?? widget.lines;
    final lines = q.isEmpty && least == null
        ? all
        : [
            for (final l in all)
              if (l.text.toLowerCase().contains(q) && (least == null || (l.level?.index ?? -1) >= least.index)) l,
          ];
    final list = lines.isEmpty
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                all.isEmpty
                    ? widget.emptyText
                    : q.isEmpty
                    ? 'Nothing of this kind in these lines.'
                    : 'No lines match "${widget.query}".',
                textAlign: TextAlign.center,
                style: context.t.dim,
              ),
            ),
          )
        : Stack(
            children: [
              SelectionArea(
                // A short log starts at the top, as a list from its end would otherwise hang at the bottom.
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ListView.builder(
                    key: ObjectKey(_scroll),
                    controller: _scroll,
                    reverse: true,
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    itemCount: lines.length,
                    itemBuilder: (context, i) {
                      final at = lines.length - 1 - i;
                      return _Line(lines[at], at == 0 ? null : lines[at - 1], widget, q);
                    },
                  ),
                ),
              ),
              if (!_atEnd)
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: AppButton(
                    'Latest',
                    icon: LucideIcons.arrowDown,
                    kind: ButtonKind.primary,
                    onPressed: () {
                      setState(_newest);
                      return null;
                    },
                  ),
                ),
            ],
          );
    final size = widget.onTextSize;
    return Container(
      color: c.well,
      child: size == null
          ? list
          : PinchZoom(
              size: widget.textSize,
              onSize: (s) => size(s.clamp(LogView.smallest, LogView.largest)),
              child: list,
            ),
    );
  }
}

/// One line: a bar in the colour of its level, the time, and the text. Tap it for everything it holds.
class _Line extends StatelessWidget {
  const _Line(this.line, this.before, this.view, this.query);
  final LogLine line;
  final LogLine? before;
  final LogView view;
  final String query;

  @override
  Widget build(BuildContext context) {
    final c = context.c, shown = line.shown, level = line.level;
    final tone = switch (level) {
      LogLevel.error => c.error,
      LogLevel.warning => c.warning,
      _ => null,
    };
    final starts = before == null || line.command || shown.starts;
    // The time is only news when it changes.
    final time = view.showTime && starts && line.time != before?.time ? line.time : null;
    final color = line.command
        ? c.accentText
        : level == LogLevel.error
        ? c.error
        : level == LogLevel.debug
        ? c.fgFaint
        : c.fg;
    final style = context.t.code.copyWith(
      fontSize: view.textSize,
      height: 1.5,
      color: color,
      fontWeight: line.command ? FontWeight.w600 : null,
    );
    final text = Text.rich(
      TextSpan(children: _marked(shown.text, query, c.warning.withValues(alpha: 0.35))),
      softWrap: view.wrap,
      style: style,
    );
    return InkWell(
      onTap: () => _open(context),
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(10, starts ? 5 : 0, 10, 4),
        decoration: BoxDecoration(
          color: tone?.withValues(alpha: 0.07),
          border: Border(
            left: BorderSide(width: 3, color: tone ?? Colors.transparent),
            top: starts && before != null ? BorderSide(color: c.wellBorder) : BorderSide.none,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (time != null)
              Text(
                time,
                style: context.t.code.copyWith(fontSize: view.textSize * 0.84, height: 1.45, color: c.fgFaint),
              ),
            if (view.wrap) text else SingleChildScrollView(scrollDirection: Axis.horizontal, child: text),
          ],
        ),
      ),
    );
  }

  static List<TextSpan> _marked(String text, String query, Color mark) {
    if (query.isEmpty) return [TextSpan(text: text)];
    final spans = <TextSpan>[], low = text.toLowerCase();
    // Some letters change length in lower case, and then the places wouldn't match.
    if (low.length != text.length) return [TextSpan(text: text)];
    var from = 0;
    for (var at = low.indexOf(query); at >= 0; at = low.indexOf(query, from)) {
      spans
        ..add(TextSpan(text: text.substring(from, at)))
        ..add(
          TextSpan(
            text: text.substring(at, at + query.length),
            style: TextStyle(backgroundColor: mark),
          ),
        );
      from = at + query.length;
    }
    return spans..add(TextSpan(text: text.substring(from)));
  }

  void _open(BuildContext context) {
    final json = line.shown.json;
    final full = json == null ? line.text : const JsonEncoder.withIndent('  ').convert(json);
    showAppSheet<void>(
      context,
      builder: (ctx) => SheetBody(
        title: [?line.time, ?line.level?.name].join(' · ').ifEmpty('Log line'),
        buttons: [AppButton('Copy', icon: LucideIcons.copy, expand: true, onPressed: () => copyText(ctx, full))],
        child: SelectableText(full, style: context.t.code.copyWith(fontSize: 13, height: 1.55)),
      ),
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

/// True if [now] is the same log a little later: lines were added at the end, and some may have
/// dropped off the start. False if other lines are shown, for example with the debug lines added.
bool _continues(List<LogLine> before, List<LogLine> now) {
  bool endsAt(int last) {
    for (var i = 0; i < math.min(last + 1, before.length); i++) {
      if (!now[last - i]._same(before[before.length - 1 - i])) return false;
    }
    return true;
  }

  if (now.length >= before.length && endsAt(before.length - 1)) return true;
  // A few tries are enough: only a line that is often repeated matches in the wrong place.
  var tries = 50;
  for (var i = now.length - 1; i >= 0 && tries > 0; i--) {
    if (!now[i]._same(before.last)) continue;
    if (endsAt(i)) return true;
    tries--;
  }
  return false;
}
