import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import 'status.dart';

/// A figure with its name, for example 8 of 12 apps.
@immutable
class Metric {
  const Metric(this.label, this.value, {this.of, this.onTap});
  final String label;
  final int value;

  /// Shown smaller after the value.
  final int? of;
  final VoidCallback? onTap;
}

/// How everything is: one sentence, a thin bar with the shares, and a few figures.
class SummaryCard extends StatelessWidget {
  const SummaryCard({
    super.key,
    required this.tone,
    required this.title,
    required this.text,
    this.shares = const [],
    this.metrics = const [],
  });
  final Tone tone;
  final String title, text;
  final List<(Tone, int)> shares;
  final List<Metric> metrics;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shown = [
      for (final s in shares)
        if (s.$2 > 0) s,
    ];
    final cells = [for (final m in metrics) _Figure(m)];
    return Container(
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(color: c.cardBorder),
        borderRadius: BorderRadius.circular(Gap.radiusCard + 4),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              container: true,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: context.t.page),
                    const SizedBox(height: 3),
                    Text.rich(
                      TextSpan(
                        children: [
                          WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: Padding(
                              padding: const EdgeInsets.only(right: 7),
                              child: StatusDot(tone, size: 7),
                            ),
                          ),
                          TextSpan(text: text),
                        ],
                      ),
                      style: context.t.dim,
                    ),
                  ],
                ),
              ),
            ),
            if (shown.isNotEmpty)
              ExcludeSemantics(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Row(
                    spacing: 3,
                    children: [
                      for (final (tone, n) in shown)
                        Expanded(
                          flex: n,
                          child: Container(
                            height: 6,
                            decoration: BoxDecoration(
                              color: tone == Tone.neutral ? c.controlBorder : tone.of(c),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            if (cells.isNotEmpty) ...[
              Divider(height: 1, thickness: 1, color: c.cardBorder),
              if (context.largeText)
                Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: cells)
              else
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final (i, cell) in cells.indexed) ...[
                        if (i > 0) VerticalDivider(width: 1, thickness: 1, color: c.cardBorder),
                        Expanded(child: cell),
                      ],
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.metric);
  final Metric metric;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: metric.onTap != null,
    child: InkWell(
      onTap: metric.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                text: '${metric.value}',
                children: [
                  if (metric.of != null)
                    TextSpan(
                      text: ' / ${metric.of}',
                      style: context.t.dim.copyWith(color: context.c.fgFaint, letterSpacing: 0),
                    ),
                ],
              ),
              style: context.t.number.copyWith(fontSize: 19),
            ),
            Text(metric.label, style: context.t.caption),
          ],
        ),
      ),
    ),
  );
}
