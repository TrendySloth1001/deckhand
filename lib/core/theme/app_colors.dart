import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_look.dart';

export 'app_look.dart';

/// Which greys the screens are built on.
enum SurfaceStyle {
  neutral('Neutral', 'Plain greys, as on the website.'),
  tinted('Tinted', 'Greys with a hint of your colour.'),
  warm('Warm', 'Like paper, softer on the eyes.'),
  cool('Cool', 'Greys with a hint of blue.'),
  black('Black', 'Pure black in dark mode, for OLED screens.');

  const SurfaceStyle(this.label, this.help);
  final String label;
  final String help;
}

/// A named accent. The first is Coolify's own violet.
class Accent {
  const Accent(this.id, this.name, this.color);
  final String id;
  final String name;
  final Color color;
}

const accents = <Accent>[
  Accent('violet', 'Violet', Color(0xFF6B16ED)),
  Accent('indigo', 'Indigo', Color(0xFF4F46E5)),
  Accent('blue', 'Blue', Color(0xFF2563EB)),
  Accent('sky', 'Sky', Color(0xFF0284C7)),
  Accent('cyan', 'Cyan', Color(0xFF0891B2)),
  Accent('teal', 'Teal', Color(0xFF0D9488)),
  Accent('green', 'Green', Color(0xFF16A34A)),
  Accent('lime', 'Lime', Color(0xFF65A30D)),
  Accent('gold', 'Gold', Color(0xFFCA8A04)),
  Accent('amber', 'Amber', Color(0xFFD97706)),
  Accent('orange', 'Orange', Color(0xFFEA580C)),
  Accent('red', 'Red', Color(0xFFDC2626)),
  Accent('rose', 'Rose', Color(0xFFE11D48)),
  Accent('pink', 'Pink', Color(0xFFDB2777)),
  Accent('fuchsia', 'Fuchsia', Color(0xFFC026D3)),
  Accent('graphite', 'Graphite', Color(0xFF64748B)),
];

double _luminance(Color c) => c.computeLuminance();

double contrast(Color a, Color b) {
  final la = _luminance(a), lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Moves [color] towards black or white until it can be read on [on].
Color readableOn(Color color, Color on, {double ratio = 4.5}) {
  final target = _luminance(on) > 0.5 ? Colors.black : Colors.white;
  for (var i = 0; i <= 20; i++) {
    final c = Color.lerp(color, target, i / 20)!;
    if (contrast(c, on) >= ratio) return c;
  }
  return target;
}

/// Every colour in the app. Read it with `context.c`; never write a colour in a screen.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.dark,
    required this.app,
    required this.card,
    required this.cardBorder,
    required this.well,
    required this.wellBorder,
    required this.raised,
    required this.selected,
    required this.control,
    required this.controlBorder,
    required this.fg,
    required this.fgDim,
    required this.fgFaint,
    required this.accent,
    required this.onAccent,
    required this.accentDepth,
    required this.accentText,
    required this.accentTint,
    required this.accentBorder,
    required this.success,
    required this.warning,
    required this.error,
    required this.terminalBg,
  });

  /// Builds a whole theme from one accent.
  factory AppColors.from({
    required Color accent,
    required Brightness brightness,
    SurfaceStyle surface = SurfaceStyle.neutral,
    bool strong = false,
  }) {
    final dark = brightness == Brightness.dark;
    final hint = switch (surface) {
      SurfaceStyle.tinted => accent,
      SurfaceStyle.warm => const Color(0xFFD97706),
      SurfaceStyle.cool => const Color(0xFF3B82F6),
      SurfaceStyle.neutral || SurfaceStyle.black => null,
    };
    Color tint(Color base, [double amount = 0.035]) =>
        hint == null ? base : Color.lerp(base, hint, dark ? amount * 1.6 : amount)!;
    // White stays white with a tint of the accent, as on the website.
    final paper = surface == SurfaceStyle.warm || surface == SurfaceStyle.cool;
    final white = paper ? tint(Colors.white, 0.02) : Colors.white;
    final black = surface == SurfaceStyle.black;
    final app = dark ? (black ? Colors.black : tint(const Color(0xFF0A0A0A))) : white;
    final card = dark ? tint(Color(black ? 0xFF0B0B0B : 0xFF121212)) : tint(const Color(0xFFFAFAFA));
    final well = dark ? tint(Color(black ? 0xFF050505 : 0xFF0D0D0D)) : Colors.white;
    // A little lighter in the dark, unless that makes white text on it too faint.
    final lighter = dark ? Color.lerp(accent, Colors.white, 0.10)! : accent;
    final bright = contrast(Colors.white, lighter) < 4.5 && contrast(Colors.white, accent) >= 4.5 ? accent : lighter;
    final raised = dark ? tint(const Color(0xFF1B1B1B)) : Colors.white;
    // The surface with the least contrast, so text that passes here passes everywhere.
    final hardest = dark ? raised : card;
    // Strong contrast also draws the lines between things clearly.
    Color line(Color c) => strong ? (dark ? const Color(0x66FFFFFF) : const Color(0x73000000)) : c;
    return AppColors(
      dark: dark,
      app: app,
      card: card,
      cardBorder: line(dark ? const Color(0x14FFFFFF) : const Color(0x17000000)),
      well: well,
      wellBorder: line(dark ? const Color(0x12FFFFFF) : const Color(0x14000000)),
      raised: raised,
      selected: dark ? const Color(0x14FFFFFF) : const Color(0x0D000000),
      control: dark ? const Color(0x0FFFFFFF) : Colors.white,
      controlBorder: strong
          ? line(const Color(0x30808080))
          : (dark ? const Color(0x1FFFFFFF) : const Color(0xFFE0E0E0)),
      fg: dark ? (strong ? Colors.white : const Color(0xFFF2F2F2)) : (strong ? Colors.black : const Color(0xFF0A0A0A)),
      fgDim: dark ? Color(strong ? 0xFFE0E0E0 : 0xFFB8B8B8) : Color(strong ? 0xFF262626 : 0xFF474747),
      fgFaint: dark ? Color(strong ? 0xFFC4C4C4 : 0xFF8F8F8F) : Color(strong ? 0xFF404040 : 0xFF6B6B6B),
      accent: bright,
      onAccent: contrast(Colors.white, bright) >= 4.5 ? Colors.white : Colors.black,
      accentDepth: Color.lerp(bright, Colors.black, 0.35)!,
      accentText: readableOn(accent, hardest),
      accentTint: accent.withValues(alpha: dark ? 0.16 : 0.07),
      accentBorder: readableOn(accent, hardest, ratio: 3).withValues(alpha: dark ? 0.28 : 0.24),
      success: dark ? const Color(0xFF3ECF6E) : const Color(0xFF15763A),
      warning: dark ? const Color(0xFFFCD452) : const Color(0xFF7D5700),
      error: dark ? const Color(0xFFF2635B) : const Color(0xFFC01B1F),
      terminalBg: dark ? (black ? Colors.black : const Color(0xFF0A0A0A)) : const Color(0xFF101010),
    );
  }

  final bool dark;

  /// Behind everything.
  final Color app;

  /// The outer panel of a section.
  final Color card;
  final Color cardBorder;

  /// The inner panel that holds a section's content.
  final Color well;
  final Color wellBorder;

  /// Sheets, menus and dialogs.
  final Color raised;
  final Color selected;

  /// Buttons and fields.
  final Color control;
  final Color controlBorder;

  final Color fg;
  final Color fgDim;
  final Color fgFaint;

  /// Fills. Put [onAccent] on it.
  final Color accent;
  final Color onAccent;
  final Color accentDepth;

  /// The accent as text or an icon on a surface.
  final Color accentText;
  final Color accentTint;
  final Color accentBorder;

  final Color success;
  final Color warning;
  final Color error;
  final Color terminalBg;

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      dark: t < 0.5 ? dark : other.dark,
      app: l(app, other.app),
      card: l(card, other.card),
      cardBorder: l(cardBorder, other.cardBorder),
      well: l(well, other.well),
      wellBorder: l(wellBorder, other.wellBorder),
      raised: l(raised, other.raised),
      selected: l(selected, other.selected),
      control: l(control, other.control),
      controlBorder: l(controlBorder, other.controlBorder),
      fg: l(fg, other.fg),
      fgDim: l(fgDim, other.fgDim),
      fgFaint: l(fgFaint, other.fgFaint),
      accent: l(accent, other.accent),
      onAccent: l(onAccent, other.onAccent),
      accentDepth: l(accentDepth, other.accentDepth),
      accentText: l(accentText, other.accentText),
      accentTint: l(accentTint, other.accentTint),
      accentBorder: l(accentBorder, other.accentBorder),
      success: l(success, other.success),
      warning: l(warning, other.warning),
      error: l(error, other.error),
      terminalBg: l(terminalBg, other.terminalBg),
    );
  }
}

/// Text styles, matched to the website's sizes and a little larger for touch.
class AppText {
  const AppText(this._c, [this._look = const AppLook()]);
  final AppColors _c;
  final AppLook _look;

  String? get sans => _look.sans;
  String get mono => _look.mono;

  TextStyle get page => TextStyle(
    fontFamily: sans,
    fontSize: 20,
    height: 1.3,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
    color: _c.fg,
  );
  TextStyle get title =>
      TextStyle(fontFamily: sans, fontSize: 14, height: 1.4, fontWeight: FontWeight.w600, color: _c.fg);
  TextStyle get section =>
      TextStyle(fontFamily: sans, fontSize: 13, height: 1.5, fontWeight: FontWeight.w600, color: _c.fgDim);
  TextStyle get body => TextStyle(fontFamily: sans, fontSize: 14, height: 1.45, color: _c.fg);
  TextStyle get dim => TextStyle(fontFamily: sans, fontSize: 13, height: 1.45, color: _c.fgDim);
  TextStyle get caption => TextStyle(fontFamily: sans, fontSize: 12, height: 1.4, color: _c.fgFaint);
  TextStyle get code => TextStyle(fontFamily: mono, fontSize: 12.5, height: 1.5, color: _c.fg);
  TextStyle get number => TextStyle(
    fontFamily: sans,
    fontSize: 22,
    height: 1.2,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.4,
    color: _c.fg,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

extension AppThemeContext on BuildContext {
  AppColors get c => Theme.of(this).extension<AppColors>()!;
  AppLook get look => Theme.of(this).extension<AppLook>() ?? const AppLook();
  AppText get t => AppText(c, look);

  /// True when the phone's letters are set so large that things side by side no longer fit.
  bool get largeText => MediaQuery.textScalerOf(this).scale(14) / 14 > 1.4;
}

/// Shared measurements.
abstract final class Gap {
  static const xs = 4.0, s = 8.0, m = 12.0, l = 16.0, xl = 24.0;
  static const radiusCard = 10.0, radiusControl = 6.0, radiusSheet = 16.0;

  /// The smallest thing a finger should have to hit.
  static const touch = 44.0;
}

ThemeData buildTheme(AppColors c, {AppLook look = const AppLook(), bool still = false}) {
  final brightness = c.dark ? Brightness.dark : Brightness.light;
  final scheme = ColorScheme.fromSeed(seedColor: c.accent, brightness: brightness).copyWith(
    primary: c.accent,
    onPrimary: c.onAccent,
    surface: c.app,
    onSurface: c.fg,
    error: c.error,
    outline: c.controlBorder,
    outlineVariant: c.cardBorder,
  );
  final text = AppText(c, look);
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: look.sans,
    pageTransitionsTheme: still
        ? PageTransitionsTheme(builders: {for (final p in TargetPlatform.values) p: const _NoTransition()})
        : null,
    scaffoldBackgroundColor: c.app,
    canvasColor: c.app,
    dividerColor: c.cardBorder,
    splashFactory: NoSplash.splashFactory,
    highlightColor: c.selected,
    splashColor: Colors.transparent,
    textTheme: TextTheme(bodyMedium: text.body, bodyLarge: text.body, bodySmall: text.caption, titleMedium: text.title),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.accentText,
      selectionColor: c.accentText.withValues(alpha: 0.28),
      selectionHandleColor: c.accentText,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.accentText),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: c.fg, borderRadius: look.round(6)),
      textStyle: TextStyle(fontFamily: look.sans, fontSize: 12, color: c.app),
    ),
    extensions: [c, look],
  );
}

/// Shows the next page at once.
class _NoTransition extends PageTransitionsBuilder {
  const _NoTransition();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}
