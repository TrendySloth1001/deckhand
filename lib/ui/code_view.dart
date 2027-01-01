import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_colors.dart';
import 'buttons.dart';
import 'sheets.dart';

/// Copies and says so. Set [secret] for passwords: the clipboard is then cleared after a minute.
Future<void> copyText(BuildContext context, String text, {String what = 'Copied', bool secret = false}) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) toast(context, secret ? '$what. Cleared from the clipboard in a minute.' : what);
  if (secret) {
    Future<void>.delayed(const Duration(minutes: 1), () async {
      final now = await Clipboard.getData(Clipboard.kTextPlain);
      if (now?.text == text) await Clipboard.setData(const ClipboardData(text: ''));
    });
  }
}

/// Read-only code or configuration, with a copy button.
class CodeView extends StatelessWidget {
  const CodeView(this.code, {super.key, this.maxHeight = 320, this.copyable = true});
  final String code;
  final double maxHeight;
  final bool copyable;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Stack(children: [
      Container(
        width: double.infinity,
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(color: c.control, border: Border.all(color: c.wellBorder), borderRadius: BorderRadius.circular(8)),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(10, 10, copyable ? 44 : 10, 10),
          child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: SelectableText(code, style: context.t.code)),
        ),
      ),
      if (copyable) Positioned(right: 0, top: 0, child: AppIconButton(LucideIcons.copy, label: 'Copy', size: 15, onPressed: () => copyText(context, code))),
    ]);
  }
}

class LogLine {
  const LogLine(this.text, {this.time, this.error = false, this.command = false});
  final String text;
  final String? time;
  final bool error;

  /// A command that was run, shown brighter than its output.
  final bool command;
}

/// Log lines on a dark background. Follows new lines until you scroll up.
class LogView extends StatefulWidget {
  const LogView({super.key, required this.lines, this.follow = true, this.query = '', this.wrap = true, this.showTime = true, this.emptyText = 'No log lines yet.'});
  final List<LogLine> lines;
  final bool follow;

  /// Keeps only lines that contain this.
  final String query;
  final bool wrap;
  final bool showTime;
  final String emptyText;

  @override
  State<LogView> createState() => _LogViewState();
}

class _LogViewState extends State<LogView> {
  final _scroll = ScrollController();
  bool _atEnd = true;

  static final _ansi = RegExp(r'\x1B\[[0-9;?]*[A-Za-z]');

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final end = _scroll.offset >= _scroll.position.maxScrollExtent - 40;
      if (end != _atEnd) setState(() => _atEnd = end);
    });
    _toEnd();
  }

  @override
  void didUpdateWidget(LogView old) {
    super.didUpdateWidget(old);
    if (widget.follow && _atEnd && !identical(old.lines, widget.lines)) _toEnd();
  }

  void _toEnd() {
    if (!widget.follow) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final q = widget.query.toLowerCase();
    final lines = q.isEmpty ? widget.lines : [for (final l in widget.lines) if (l.text.toLowerCase().contains(q)) l];
    const plain = Color(0xFFD4D4D4), faint = Color(0xFF8A8A8A), bad = Color(0xFFFF8A80);
    return Container(
      color: c.terminalBg,
      child: lines.isEmpty
          ? Center(child: Text(q.isEmpty ? widget.emptyText : 'No lines match "${widget.query}".', style: context.t.dim.copyWith(color: faint)))
          : Stack(children: [
              SelectionArea(
                child: ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  itemCount: lines.length,
                  itemBuilder: (_, i) {
                    final l = lines[i];
                    final text = Text.rich(
                      TextSpan(children: [
                        if (widget.showTime && l.time != null) TextSpan(text: '${l.time}  ', style: const TextStyle(color: faint)),
                        TextSpan(text: l.text.replaceAll(_ansi, ''), style: TextStyle(color: l.error ? bad : l.command ? Colors.white : plain, fontWeight: l.command ? FontWeight.w600 : null)),
                      ]),
                      softWrap: widget.wrap,
                      style: context.t.code.copyWith(fontSize: 11.5, height: 1.55),
                    );
                    return widget.wrap ? text : SingleChildScrollView(scrollDirection: Axis.horizontal, child: text);
                  },
                ),
              ),
              if (!_atEnd)
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: AppButton('Latest', icon: LucideIcons.arrowDown, kind: ButtonKind.primary, onPressed: () => _scroll.jumpTo(_scroll.position.maxScrollExtent)),
                ),
            ]),
    );
  }
}
