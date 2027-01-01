import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import 'status.dart';

/// Amber from 75%, red from 90%.
Tone usageTone(double? percent) => percent == null
    ? Tone.neutral
    : percent >= 90
        ? Tone.error
        : percent >= 75
            ? Tone.warning
            : Tone.accent;

/// A name, a figure and a thin bar.
class UsageBar extends StatelessWidget {
  const UsageBar({super.key, required this.label, required this.percent, required this.text});
  final String label;
  final double? percent;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final name = Text(label, style: context.t.caption);
    final figure = Text(text, textAlign: context.largeText ? null : TextAlign.end, overflow: context.largeText ? null : TextOverflow.ellipsis, style: context.t.dim.copyWith(color: c.fg, fontFeatures: const [FontFeature.tabularFigures()]));
    return Semantics(
      container: true,
      label: '$label, $text',
      excludeSemantics: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (context.largeText) ...[name, figure] else Row(children: [Expanded(child: name), const SizedBox(width: 8), Expanded(child: figure)]),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(minHeight: 5, value: ((percent ?? 0) / 100).clamp(0, 1), backgroundColor: c.selected, color: usageTone(percent).of(c)),
        ),
      ]),
    );
  }
}
