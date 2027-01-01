import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_colors.dart';
import 'status.dart';

/// A figure or a word with its name, for example 8 of 12 apps, or the branch main.
@immutable
class Metric {
  const Metric(this.label, this.value, {this.of, this.onTap});
  final String label;

  /// A number, or a short text, which is drawn smaller.
  final Object value;

  /// Shown smaller after the value.
  final int? of;
  final VoidCallback? onTap;
}

/// An address under the status, or another thing to open.
@immutable
class SummaryLink {
  const SummaryLink(this.label, this.onTap, {this.icon = LucideIcons.globe, this.external = true});
  final String label;
  final VoidCallback onTap;
  final IconData icon;

  /// Leaves the app.
  final bool external;
}

/// How everything is: one sentence, a thin bar with the shares, and a few figures.
class SummaryCard extends StatelessWidget {
  const SummaryCard({
    super.key,
    required this.tone,
    required this.title,
    required this.text,
    this.pulse = false,
    this.links = const [],
    this.shares = const [],
    this.metrics = const [],
  });
  final Tone tone;
  final String title, text;

  /// While the status is still changing.
  final bool pulse;
  final List<SummaryLink> links;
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
                              child: StatusDot(tone, size: 7, pulse: pulse),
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
            for (final l in links) ...[Divider(height: 1, thickness: 1, color: c.cardBorder), _Link(l)],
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

class _Link extends StatelessWidget {
  const _Link(this.link);
  final SummaryLink link;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Semantics(
      container: true,
      button: true,
      child: InkWell(
        onTap: link.onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              spacing: 10,
              children: [
                Icon(link.icon, size: 16, color: c.accentText),
                Expanded(
                  child: Text(
                    link.label,
                    maxLines: context.largeText ? null : 1,
                    overflow: context.largeText ? null : TextOverflow.ellipsis,
                    style: context.t.body.copyWith(color: c.accentText, fontWeight: FontWeight.w500),
                  ),
                ),
                Icon(link.external ? LucideIcons.arrowUpRight : LucideIcons.chevronRight, size: 16, color: c.fgFaint),
              ],
            ),
          ),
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
              maxLines: context.largeText ? null : 1,
              overflow: context.largeText ? null : TextOverflow.ellipsis,
              style: metric.value is int
                  ? context.t.number.copyWith(fontSize: 19)
                  : context.t.body.copyWith(fontWeight: FontWeight.w600, height: 1.5),
            ),
            Text(metric.label, style: context.t.caption),
          ],
        ),
      ),
    ),
  );
}
