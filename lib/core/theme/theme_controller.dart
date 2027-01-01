import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/prefs.dart';
import 'app_colors.dart';
import 'terminal_colors.dart';

export 'terminal_colors.dart';

@immutable
class ThemeChoice {
  const ThemeChoice({
    this.mode = ThemeMode.system,
    this.accentId = 'violet',
    this.customColor = const Color(0xFF6B16ED),
    this.surface = SurfaceStyle.neutral,
    this.strong = false,
    this.font = AppFont.geist,
    this.codeFont = CodeFont.geist,
    this.textSize = 1,
    this.corners = Corners.normal,
    this.spacing = Spacing.normal,
    this.still = false,
    this.tabNames = true,
    this.terminal = TerminalColors.app,
  });

  final ThemeMode mode;

  /// An id from [accents], or 'custom' for [customColor].
  final String accentId;
  final Color customColor;
  final SurfaceStyle surface;

  /// Darker letters and clearer lines.
  final bool strong;
  final AppFont font;
  final CodeFont codeFont;

  /// On top of the size set in the phone itself.
  final double textSize;
  final Corners corners;
  final Spacing spacing;

  /// Without moving pictures between pages.
  final bool still;

  /// Whether the open tab says its name in the bottom bar.
  final bool tabNames;
  final TerminalColors terminal;

  static const textSizes = [0.85, 0.92, 1.0, 1.1, 1.2, 1.35];

  Color get accent => accentId == 'custom'
      ? customColor
      : accents.firstWhere((a) => a.id == accentId, orElse: () => accents.first).color;

  ThemeChoice copyWith({
    ThemeMode? mode,
    String? accentId,
    Color? customColor,
    SurfaceStyle? surface,
    bool? strong,
    AppFont? font,
    CodeFont? codeFont,
    double? textSize,
    Corners? corners,
    Spacing? spacing,
    bool? still,
    bool? tabNames,
    TerminalColors? terminal,
  }) => ThemeChoice(
    mode: mode ?? this.mode,
    accentId: accentId ?? this.accentId,
    customColor: customColor ?? this.customColor,
    surface: surface ?? this.surface,
    strong: strong ?? this.strong,
    font: font ?? this.font,
    codeFont: codeFont ?? this.codeFont,
    textSize: textSize ?? this.textSize,
    corners: corners ?? this.corners,
    spacing: spacing ?? this.spacing,
    still: still ?? this.still,
    tabNames: tabNames ?? this.tabNames,
    terminal: terminal ?? this.terminal,
  );

  ThemeData theme(Brightness b) => buildTheme(
    AppColors.from(accent: accent, brightness: b, surface: surface, strong: strong),
    look: AppLook(font: font, codeFont: codeFont, corners: corners, spacing: spacing),
    still: still,
  );

  /// The phone's own text size and animations, with what was chosen here.
  MediaQueryData media(MediaQueryData phone) => phone.copyWith(
    textScaler: textSize == 1 ? null : TextScaler.linear(phone.textScaler.scale(14) / 14 * textSize),
    disableAnimations: still ? true : null,
  );

  Object get _all => (
    (mode, accentId, accentId == 'custom' ? customColor : null, surface, strong, font, codeFont),
    (textSize, corners, spacing, still, tabNames, terminal),
  );

  @override
  bool operator ==(Object other) => other is ThemeChoice && other._all == _all;
  @override
  int get hashCode => _all.hashCode;
}

final themeProvider = NotifierProvider<ThemeController, ThemeChoice>(ThemeController.new);

class ThemeController extends Notifier<ThemeChoice> {
  @override
  ThemeChoice build() {
    final p = ref.watch(prefsProvider);
    T named<T extends Enum>(List<T> all, String key, T usual) => all.asNameMap()[p.getString('theme.$key')] ?? usual;
    final size = p.getDouble('theme.textSize') ?? 1;
    return ThemeChoice(
      mode: named(ThemeMode.values, 'mode', ThemeMode.system),
      accentId: p.getString('theme.accent') ?? 'violet',
      customColor: Color(p.getInt('theme.custom') ?? 0xFF6B16ED),
      surface: named(SurfaceStyle.values, 'surface', SurfaceStyle.neutral),
      strong: p.getBool('theme.strong') ?? false,
      font: named(AppFont.values, 'font', AppFont.geist),
      codeFont: named(CodeFont.values, 'codeFont', CodeFont.geist),
      textSize: ThemeChoice.textSizes.contains(size) ? size : 1,
      corners: named(Corners.values, 'corners', Corners.normal),
      spacing: named(Spacing.values, 'spacing', Spacing.normal),
      still: p.getBool('theme.still') ?? false,
      tabNames: p.getBool('theme.tabNames') ?? true,
      terminal: named(TerminalColors.values, 'terminal', TerminalColors.app),
    );
  }

  void set(ThemeChoice next) {
    state = next;
    final p = ref.read(prefsProvider);
    p
      ..setString('theme.mode', next.mode.name)
      ..setString('theme.accent', next.accentId)
      ..setInt('theme.custom', next.customColor.toARGB32())
      ..setString('theme.surface', next.surface.name)
      ..setBool('theme.strong', next.strong)
      ..setString('theme.font', next.font.name)
      ..setString('theme.codeFont', next.codeFont.name)
      ..setDouble('theme.textSize', next.textSize)
      ..setString('theme.corners', next.corners.name)
      ..setString('theme.spacing', next.spacing.name)
      ..setBool('theme.still', next.still)
      ..setBool('theme.tabNames', next.tabNames)
      ..setString('theme.terminal', next.terminal.name);
  }
}
