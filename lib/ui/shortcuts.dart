import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

@immutable
class Shortcut {
  const Shortcut(this.label, this.icon, this.onTap);
  final String label;
  final IconData icon;
  final VoidCallback onTap;
}

/// A row of the places people open most from a details page.
class ShortcutBar extends StatelessWidget {
  const ShortcutBar(this.items, {super.key});
  final List<Shortcut> items;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Large letters need wider tiles, which then go over several rows.
      final least = 62 * MediaQuery.textScalerOf(context).scale(12) / 12;
      final across = ((box.maxWidth + 8) / (least + 8)).floor().clamp(1, items.length);
      final width = (box.maxWidth - 8 * (across - 1)) / across;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [for (final i in items) SizedBox(width: width, child: _Tile(i))],
      );
    },
  );
}

class _Tile extends StatelessWidget {
  const _Tile(this.item);
  final Shortcut item;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final shape = BorderRadius.circular(Gap.radiusCard);
    return Semantics(
      container: true,
      button: true,
      child: Material(
        color: c.card,
        shape: RoundedRectangleBorder(borderRadius: shape, side: BorderSide(color: c.cardBorder)),
        child: InkWell(
          borderRadius: shape,
          onTap: item.onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 2),
            child: Column(
              children: [
                Icon(item.icon, size: 19, color: c.accentText),
                const SizedBox(height: 5),
                Text(
                  item.label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.fade,
                  style: context.t.caption.copyWith(color: c.fg, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
