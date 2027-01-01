import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// A tile with the first letter of a name, in a colour that stays the same for that name.
class Monogram extends StatelessWidget {
  const Monogram(this.name, {super.key, this.size = 32});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final letter = RegExp(r'[\p{L}\p{N}]', unicode: true).stringMatch(name)?.toUpperCase() ?? '?';
    final color = accents[name.codeUnits.fold(7, (h, u) => (h * 31 + u) & 0xFFFFFF) % accents.length].color;
    final back = Color.alphaBlend(color.withValues(alpha: c.dark ? 0.22 : 0.11), c.well);
    return LogoTile(
      size: size,
      color: back,
      child: Text(
        letter,
        textScaler: TextScaler.noScaling,
        style: context.t.title.copyWith(fontSize: size * 0.44, height: 1, color: readableOn(color, back)),
      ),
    );
  }
}

/// The rounded square that logos, letters and icons sit in.
class LogoTile extends StatelessWidget {
  const LogoTile({super.key, required this.size, required this.child, this.color});
  final double size;
  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(size * 0.25);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color ?? context.c.control, borderRadius: shape),
        foregroundDecoration: BoxDecoration(border: Border.all(color: context.c.cardBorder), borderRadius: shape),
        child: child,
      ),
    );
  }
}
