import 'package:flutter/material.dart';

/// The letters of the app. All but the phone's own are part of it, so nothing is loaded from the internet.
enum AppFont {
  geist('Geist', 'Geist', "Coolify's own"),
  inter('Inter', 'Inter', 'Plain and neutral'),
  plex('IBM Plex', 'PlexSans', 'A little technical'),
  figtree('Figtree', 'Figtree', 'Round and friendly'),
  atkinson('Atkinson', 'Atkinson', 'Made to be easy to read'),
  phone("Phone's font", null, 'The one your phone uses');

  const AppFont(this.label, this.family, this.help);
  final String label, help;
  final String? family;
}

/// For logs, code and the terminal.
enum CodeFont {
  geist('Geist Mono', 'GeistMono'),
  jetbrains('JetBrains Mono', 'JetBrainsMono'),
  plex('IBM Plex Mono', 'PlexMono');

  const CodeFont(this.label, this.family);
  final String label, family;
}

enum Corners {
  square('Square', 0),
  slight('Slight', 0.55),
  normal('Normal', 1),
  round('Round', 1.7);

  const Corners(this.label, this.factor);
  final String label;
  final double factor;
}

enum Spacing {
  compact('Compact', 0.55),
  normal('Normal', 1),
  roomy('Roomy', 1.5);

  const Spacing(this.label, this.factor);
  final String label;
  final double factor;
}

/// Letters, corners and spacing: everything about the look that isn't a colour. Read it with `context.look`.
@immutable
class AppLook extends ThemeExtension<AppLook> {
  const AppLook({
    this.font = AppFont.geist,
    this.codeFont = CodeFont.geist,
    this.corners = Corners.normal,
    this.spacing = Spacing.normal,
  });
  final AppFont font;
  final CodeFont codeFont;
  final Corners corners;
  final Spacing spacing;

  String? get sans => font.family;
  String get mono => codeFont.family;

  /// A corner that is [size] in the normal look.
  Radius corner(double size) => Radius.circular(size * corners.factor);
  BorderRadius round(double size) => BorderRadius.all(corner(size));

  /// Room that is [size] in the normal look.
  double space(double size) => size * spacing.factor;

  /// The height of a row, which a finger can always hit.
  double height(double size) => switch (spacing) {
    Spacing.compact => 44,
    Spacing.normal => size,
    Spacing.roomy => size + 8,
  };

  @override
  AppLook copyWith() => this;

  @override
  AppLook lerp(AppLook? other, double t) => t < 0.5 ? this : other ?? this;
}
