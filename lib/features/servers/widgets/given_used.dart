import 'package:flutter/material.dart';

import '../../../ui/ui.dart';

/// One bar for what was given, what of it is ready to use, and what is in use, with the amounts below.
class GivenUsed extends StatelessWidget {
  const GivenUsed({
    super.key,
    required this.icon,
    required this.title,
    required this.given,
    required this.used,
    required this.show,
    this.ready,
    this.readyLabel = 'Ready to use',
    this.note,
  });
  final IconData icon;
  final String title;
  final double? given, ready, used;
  final String Function(double) show;
  final String readyLabel;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final c = context.c, t = context.t;
    final full = given ?? ready;
    final base = ready ?? given;
    final percent = used == null || base == null || base == 0 ? null : used! * 100 / base;
    final color = usageTone(percent).of(c);
    double part(double? v) => v == null || full == null || full == 0 ? 0 : (v / full).clamp(0, 1).toDouble();
    Widget fill(double share, Color color) => TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: share),
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => FractionallySizedBox(
        alignment: Alignment.centerLeft,
        // A little always shows, so that something very small isn't taken for nothing.
        widthFactor: share == 0 ? 0 : v.clamp(0.012, 1),
        child: ColoredBox(color: color),
      ),
    );
    final soft = Color.alphaBlend(color.withValues(alpha: 0.28), c.card);
    final share = percent == null ? null : Text('${percent.round()}% in use', style: t.dim.copyWith(color: color));
    return MergeSemantics(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: context.look.space(14)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: c.fgFaint),
                const SizedBox(width: 8),
                Expanded(child: Text(title, style: t.title)),
                if (share != null && !context.largeText) share,
              ],
            ),
            if (share != null && context.largeText) share,
            const SizedBox(height: 10),
            ExcludeSemantics(
              child: ClipRRect(
                borderRadius: context.look.round(5),
                child: SizedBox(
                  height: 14,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: c.selected),
                      if (ready != null) fill(part(ready), soft),
                      fill(part(used), color),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 18,
              runSpacing: 6,
              children: [
                if (given != null) _Key(c.controlBorder, 'Given', show(given!)),
                if (ready != null) _Key(soft, readyLabel, show(ready!)),
                _Key(color, 'In use', used == null ? '–' : show(used!)),
              ],
            ),
            if (note != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(note!, style: t.caption),
              ),
          ],
        ),
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key(this.color, this.label, this.value);
  final Color color;
  final String label, value;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Container(
            width: 9,
            height: 9,
            margin: const EdgeInsets.only(right: 6),
            decoration: BoxDecoration(color: color, borderRadius: context.look.round(3)),
          ),
        ),
        TextSpan(text: '$label  ', style: context.t.caption),
        TextSpan(
          text: value,
          style: context.t.body.copyWith(
            fontWeight: FontWeight.w500,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    ),
  );
}
