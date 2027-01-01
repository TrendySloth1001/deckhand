import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_controller.dart';

/// Looks that go well together, to start from.
const looks = <(String, String, ThemeChoice)>[
  ('Coolify', 'The look of the website', ThemeChoice()),
  (
    'Midnight',
    'Black and blue, for the evening',
    ThemeChoice(
      mode: ThemeMode.dark,
      accentId: 'blue',
      surface: SurfaceStyle.black,
      font: AppFont.inter,
      terminal: TerminalColors.nord,
    ),
  ),
  (
    'Paper',
    'Warm and light, like a notebook',
    ThemeChoice(
      mode: ThemeMode.light,
      accentId: 'orange',
      surface: SurfaceStyle.warm,
      font: AppFont.plex,
      codeFont: CodeFont.plex,
      corners: Corners.slight,
      terminal: TerminalColors.paper,
    ),
  ),
  (
    'Ocean',
    'Cool, round and roomy',
    ThemeChoice(
      accentId: 'cyan',
      surface: SurfaceStyle.cool,
      font: AppFont.figtree,
      corners: Corners.round,
      spacing: Spacing.roomy,
      terminal: TerminalColors.solarized,
    ),
  ),
  (
    'Console',
    'Square, tight and green',
    ThemeChoice(
      mode: ThemeMode.dark,
      accentId: 'green',
      surface: SurfaceStyle.black,
      font: AppFont.plex,
      codeFont: CodeFont.jetbrains,
      corners: Corners.square,
      spacing: Spacing.compact,
      terminal: TerminalColors.matrix,
    ),
  ),
  (
    'Easy to read',
    'Larger letters, strong contrast',
    ThemeChoice(font: AppFont.atkinson, textSize: 1.2, strong: true, accentId: 'indigo'),
  ),
];
