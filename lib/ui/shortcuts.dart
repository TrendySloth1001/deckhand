import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/theme/app_colors.dart';

@immutable
class Shortcut {
  const Shortcut(this.label, this.icon, this.detail, this.onTap);
  final String label;
  final IconData icon;

  /// A few words on what is there.
  final String detail;
  final VoidCallback onTap;
}

/// The places people open from a details page, as a list. In two columns where there is room.
class ShortcutList extends StatelessWidget {
  const ShortcutList(this.items, {super.key});
  final List<Shortcut> items;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(color: c.cardBorder),
        borderRadius: BorderRadius.circular(Gap.radiusCard + 4),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(
          builder: (context, box) {
            final across = box.maxWidth >= 620 && !context.largeText ? 2 : 1;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < items.length; i += across) ...[
                  // Starts at the names, so that the icons read as one column.
                  if (i > 0) Divider(height: 1, thickness: 1, indent: across == 1 ? 60 : 0, color: c.cardBorder),
                  Row(
                    children: [
                      for (var j = i; j < i + across; j++)
                        Expanded(child: j < items.length ? _Row(items[j]) : const SizedBox.shrink()),
                    ],
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.item);
  final Shortcut item;

  @override
  Widget build(BuildContext context) {
    final c = context.c, t = context.t;
    final lines = context.largeText ? null : 1;
    final cut = context.largeText ? null : TextOverflow.ellipsis;
    return Semantics(
      container: true,
      button: true,
      child: InkWell(
        onTap: item.onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: c.accentTint, borderRadius: BorderRadius.circular(10)),
                child: Icon(item.icon, size: 17, color: c.accentText),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.label,
                      maxLines: lines,
                      overflow: cut,
                      style: t.body.copyWith(fontWeight: FontWeight.w500),
                    ),
                    Text(item.detail, maxLines: lines, overflow: cut, style: t.caption),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(LucideIcons.chevronRight, size: 16, color: c.fgFaint),
            ],
          ),
        ),
      ),
    );
  }
}
