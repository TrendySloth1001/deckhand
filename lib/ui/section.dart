import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// Coolify's settings section: a soft outer card with a small heading, and an inner panel with the content.
class AppSection extends StatelessWidget {
  const AppSection({super.key, this.title, this.subtitle, this.actions = const [], required this.child, this.padded = true});

  final String? title;
  final String? subtitle;

  /// Small buttons at the right of the heading, such as Edit.
  final List<Widget> actions;
  final Widget child;

  /// False for content that reaches the edges, such as a list of rows.
  final bool padded;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      decoration: BoxDecoration(color: c.card, border: Border.all(color: c.cardBorder), borderRadius: BorderRadius.circular(Gap.radiusCard + 2)),
      padding: const EdgeInsets.all(6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null)
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 38),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 2, 2, 6),
                child: LayoutBuilder(builder: (context, size) {
                  final heading = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Semantics(container: true, header: true, child: Text(title!, style: context.t.section)),
                    if (subtitle != null) Semantics(container: true, child: Text(subtitle!, style: context.t.caption)),
                  ]);
                  if (actions.isEmpty) return Align(alignment: Alignment.centerLeft, child: heading);
                  final buttons = Wrap(spacing: 6, children: actions);
                  // With large text the buttons would leave no room for the words.
                  if (size.maxWidth / MediaQuery.textScalerOf(context).scale(1) < 220) {
                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [heading, buttons]);
                  }
                  return Row(children: [Expanded(child: heading), const SizedBox(width: 8), ConstrainedBox(constraints: BoxConstraints(maxWidth: size.maxWidth * 0.68), child: buttons)]);
                }),
              ),
            ),
          Container(
            decoration: BoxDecoration(color: c.well, border: Border.all(color: c.wellBorder), borderRadius: BorderRadius.circular(Gap.radiusCard - 2)),
            clipBehavior: Clip.antiAlias,
            padding: padded ? const EdgeInsets.all(12) : EdgeInsets.zero,
            // Each row or text inside is read on its own, not the whole section in one go.
            child: Semantics(container: true, explicitChildNodes: true, child: child),
          ),
        ],
      ),
    );
  }
}

/// A single bordered card, for grids and summaries.
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(12), this.selected = false});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Material(
      color: selected ? c.accentTint : c.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Gap.radiusCard), side: BorderSide(color: selected ? c.accentText : c.cardBorder)),
      clipBehavior: Clip.antiAlias,
      child: Semantics(container: true, button: onTap == null ? null : true, child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child))),
    );
  }
}

/// A plain heading over a group of cards or sections.
class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.subtitle, this.action});
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6, top: 4),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Semantics(container: true, header: true, child: Text(title, style: context.t.title)),
              if (subtitle != null) Semantics(container: true, child: Text(subtitle!, style: context.t.caption)),
            ]),
          ),
          ?action,
        ]),
      );
}
