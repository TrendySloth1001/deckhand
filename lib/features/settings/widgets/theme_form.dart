import 'package:flutter/material.dart';

import '../../../core/theme/theme_controller.dart';
import '../../../ui/ui.dart';
import 'color_picker.dart';
import 'rows.dart';
import 'swatches.dart';
import 'theme_preview.dart';

const _modes = [Option(ThemeMode.light, 'Light'), Option(ThemeMode.dark, 'Dark'), Option(ThemeMode.system, 'System')];

String themeModeLabel(ThemeMode mode) => _modes.firstWhere((o) => o.value == mode).label;

/// Lets people choose how the app looks. Returns the choice, or null when nothing was saved.
Future<ThemeChoice?> editTheme(BuildContext context, ThemeChoice now) =>
    showAppSheet<ThemeChoice>(context, builder: (_) => _ThemeForm(now));

class _ThemeForm extends StatefulWidget {
  const _ThemeForm(this.start);
  final ThemeChoice start;
  @override
  State<_ThemeForm> createState() => _ThemeFormState();
}

class _ThemeFormState extends State<_ThemeForm> {
  late ThemeChoice _choice = widget.start;

  void _set(ThemeChoice next) => setState(() => _choice = next);

  @override
  Widget build(BuildContext context) {
    final theme = _choice.theme(switch (_choice.mode) {
      ThemeMode.light => Brightness.light,
      ThemeMode.dark => Brightness.dark,
      ThemeMode.system => MediaQuery.platformBrightnessOf(context),
    });
    // The whole sheet wears the choice, so it can be judged before it is saved.
    return Theme(
      data: theme,
      child: Builder(
        builder: (context) => Material(
          color: context.c.raised,
          child: SheetBody(
            title: 'Edit look',
            buttons: [
              AppButton(
                'Cancel',
                expand: true,
                onPressed: () {
                  Navigator.of(context).pop();
                  return null;
                },
              ),
              AppButton(
                'Save',
                kind: ButtonKind.primary,
                expand: true,
                onPressed: () {
                  Navigator.of(context).pop(_choice);
                  return null;
                },
              ),
            ],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const ThemePreview(),
                const SizedBox(height: Gap.m),
                AppSection(
                  title: 'Theme',
                  child: AppSegmented<ThemeMode>(
                    options: _modes,
                    value: _choice.mode,
                    onChanged: (mode) => _set(_choice.copyWith(mode: mode)),
                  ),
                ),
                const SizedBox(height: Gap.m),
                _accents(),
                const SizedBox(height: Gap.m),
                AppSection(
                  title: 'Surfaces',
                  padded: false,
                  child: AppRows(
                    children: [
                      for (final s in SurfaceStyle.values)
                        ChoiceRow(
                          title: s.label,
                          help: s.help,
                          selected: s == _choice.surface,
                          onTap: () => _set(_choice.copyWith(surface: s)),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _accents() {
    final custom = _choice.accentId == 'custom';
    return AppSection(
      title: 'Accent colour',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: Gap.s,
            runSpacing: Gap.s,
            children: [
              for (final a in accents)
                Swatch(
                  a.name,
                  a.color,
                  selected: a.id == _choice.accentId,
                  onTap: () => _set(_choice.copyWith(accentId: a.id)),
                ),
              Swatch(
                'Custom',
                _choice.customColor,
                selected: custom,
                onTap: () => _set(_choice.copyWith(accentId: 'custom')),
              ),
            ],
          ),
          if (custom)
            Padding(
              padding: const EdgeInsets.only(top: Gap.m),
              child: ColorPicker(
                color: _choice.customColor,
                onPicked: (color) => _set(_choice.copyWith(customColor: color)),
              ),
            ),
        ],
      ),
    );
  }
}
