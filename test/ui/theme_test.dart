import 'package:deckhand/core/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final colors = [for (final a in accents) (a.name, a.color), ('Custom yellow', const Color(0xFFFFE600)), ('Custom grey', const Color(0xFF777777))];
  for (final brightness in Brightness.values) {
    for (final surface in SurfaceStyle.values) {
      test('button text can be read on every accent, ${brightness.name} ${surface.name}', () {
        for (final (name, color) in colors) {
          final c = AppColors.from(accent: color, brightness: brightness, surface: surface);
          expect(contrast(c.onAccent, c.accent), greaterThanOrEqualTo(4.5), reason: name);
        }
      });
    }
  }
}
