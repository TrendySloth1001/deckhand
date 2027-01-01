import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_colors.dart';
import 'buttons.dart';

class LogLine {
  const LogLine(this.text, {this.time, this.error = false, this.command = false});
  final String text;
  final String? time;
  final bool error;

  /// A command that was run, shown brighter than its output.
  final bool command;

  bool _same(LogLine o) => text == o.text && time == o.time;
}

/// Log lines on a dark background. Opens at the newest line and follows new ones until you scroll up.
///
/// The list is built from its end: position 0 is the newest line. So a log of any length opens at once,
/// where a list built from the start would first have to measure every line above it.
class LogView extends StatefulWidget {
  const LogView({super.key, required this.lines, this.query = '', this.wrap = true, this.showTime = true, this.emptyText = 'No log lines yet.'});
  final List<LogLine> lines;

  /// Keeps only lines that contain this.
  final String query;
  final bool wrap;
  final bool showTime;
  final String emptyText;

  @override
  State<LogView> createState() => _LogViewState();
}

class _LogViewState extends State<LogView> {
  late ScrollController _scroll = _controller();
  bool _atEnd = true;

  /// The lines as they were when someone scrolled up. New ones wait, so the text being read stays still.
  List<LogLine>? _held;

  static final _ansi = RegExp(r'\x1B\[[0-9;?]*[A-Za-z]');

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
    if (old.query != widget.query) return _newest();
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
    final q = widget.query.toLowerCase();
    final all = _held ?? widget.lines;
    final lines = q.isEmpty ? all : [for (final l in all) if (l.text.toLowerCase().contains(q)) l];
    return Container(
      color: context.c.terminalBg,
      child: lines.isEmpty
          ? Center(child: Text(q.isEmpty ? widget.emptyText : 'No lines match "${widget.query}".', style: context.t.dim.copyWith(color: _faint)))
          : Stack(children: [
              SelectionArea(
                // A short log starts at the top, as a list from its end would otherwise hang at the bottom.
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ListView.builder(
                    key: ObjectKey(_scroll),
                    controller: _scroll,
                    reverse: true,
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    itemCount: lines.length,
                    itemBuilder: (context, i) => _line(context, lines[lines.length - 1 - i]),
                  ),
                ),
              ),
              if (!_atEnd)
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: AppButton('Latest', icon: LucideIcons.arrowDown, kind: ButtonKind.primary, onPressed: () {
                    setState(_newest);
                    return null;
                  }),
                ),
            ]),
    );
  }

  static const _plain = Color(0xFFD4D4D4), _faint = Color(0xFF8A8A8A), _bad = Color(0xFFFF8A80);

  Widget _line(BuildContext context, LogLine l) {
    final text = Text.rich(
      TextSpan(children: [
        if (widget.showTime && l.time != null) TextSpan(text: '${l.time}  ', style: const TextStyle(color: _faint)),
        TextSpan(text: l.text.replaceAll(_ansi, ''), style: TextStyle(color: l.error ? _bad : l.command ? Colors.white : _plain, fontWeight: l.command ? FontWeight.w600 : null)),
      ]),
      softWrap: widget.wrap,
      style: context.t.code.copyWith(fontSize: 11.5, height: 1.55),
    );
    return widget.wrap ? SizedBox(width: double.infinity, child: text) : SingleChildScrollView(scrollDirection: Axis.horizontal, child: text);
  }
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
