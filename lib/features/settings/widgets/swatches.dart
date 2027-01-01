import 'package:flutter/material.dart';

import '../../../ui/ui.dart';

class ColorDot extends StatelessWidget {
  const ColorDot(this.color, {super.key});
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 16,
    height: 16,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

/// A colour to choose, with its name.
class Swatch extends StatelessWidget {
  const Swatch(this.name, this.color, {super.key, required this.selected, required this.onTap});
  final String name;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: AppCard(
      selected: selected,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Gap.touch),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ColorDot(color),
            const SizedBox(width: Gap.s),
            Flexible(
              child: Text(name, style: context.t.dim.copyWith(color: selected ? context.c.fg : null)),
            ),
          ],
        ),
      ),
    ),
  );
}
