import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/prefs.dart';
import 'app_colors.dart';

@immutable
class ThemeChoice {
  const ThemeChoice({
    this.mode = ThemeMode.system,
    this.accentId = 'violet',
    this.customColor = const Color(0xFF6B16ED),
    this.surface = SurfaceStyle.neutral,
  });

  final ThemeMode mode;

  /// An id from [accents], or 'custom' for [customColor].
  final String accentId;
  final Color customColor;
  final SurfaceStyle surface;

  Color get accent => accentId == 'custom'
      ? customColor
      : accents.firstWhere((a) => a.id == accentId, orElse: () => accents.first).color;

  ThemeChoice copyWith({ThemeMode? mode, String? accentId, Color? customColor, SurfaceStyle? surface}) => ThemeChoice(
        mode: mode ?? this.mode,
        accentId: accentId ?? this.accentId,
        customColor: customColor ?? this.customColor,
        surface: surface ?? this.surface,
      );

  ThemeData theme(Brightness b) => buildTheme(AppColors.from(accent: accent, brightness: b, surface: surface));
}

final themeProvider = NotifierProvider<ThemeController, ThemeChoice>(ThemeController.new);

class ThemeController extends Notifier<ThemeChoice> {
  @override
  ThemeChoice build() {
    final p = ref.watch(prefsProvider);
    return ThemeChoice(
      mode: ThemeMode.values.asNameMap()[p.getString('theme.mode')] ?? ThemeMode.system,
      accentId: p.getString('theme.accent') ?? 'violet',
      customColor: Color(p.getInt('theme.custom') ?? 0xFF6B16ED),
      surface: SurfaceStyle.values.asNameMap()[p.getString('theme.surface')] ?? SurfaceStyle.neutral,
    );
  }

  void set(ThemeChoice next) {
    state = next;
    final p = ref.read(prefsProvider);
    p.setString('theme.mode', next.mode.name);
    p.setString('theme.accent', next.accentId);
    p.setInt('theme.custom', next.customColor.toARGB32());
    p.setString('theme.surface', next.surface.name);
  }
}
