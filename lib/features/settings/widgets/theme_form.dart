import 'package:flutter/material.dart';

import '../../../core/theme/theme_controller.dart';
import '../../../ui/ui.dart';
import 'color_picker.dart';
import 'rows.dart';
import 'swatches.dart';
import 'theme_preview.dart';

const _modes = [Option(ThemeMode.light, 'Light'), Option(ThemeMode.dark, 'Dark'), Option(ThemeMode.system, 'System')];

String themeModeLabel(ThemeMode mode) => _modes.firstWhere((o) => o.value == mode).label;

String textSizeLabel(double size) => size == 1 ? 'Normal' : '${(size * 100).round()}%';

/// The parts of the look that are edited together.
enum LookPart {
  colours('Colours'),
  text('Text'),
  layout('Layout'),
  terminal('Terminal');

  const LookPart(this.label);
  final String label;
}

/// Lets people change one part of the look. Returns the choice, or null when nothing was saved.
Future<ThemeChoice?> editLook(BuildContext context, LookPart part, ThemeChoice now) => showAppSheet<ThemeChoice>(
  context,
  builder: (_) => _LookSheet(title: 'Edit ${part.label.toLowerCase()}', start: now, part: part),
);

/// Shows a ready-made look before it is taken.
Future<ThemeChoice?> tryLook(BuildContext context, String name, ThemeChoice look) => showAppSheet<ThemeChoice>(
  context,
  builder: (_) => _LookSheet(title: name, start: look, save: 'Use this look'),
);

class _LookSheet extends StatefulWidget {
  const _LookSheet({required this.title, required this.start, this.part, this.save = 'Save'});
  final String title, save;
  final ThemeChoice start;

  /// Null only shows it.
  final LookPart? part;

  @override
  State<_LookSheet> createState() => _LookSheetState();
}

class _LookSheetState extends State<_LookSheet> {
  late ThemeChoice _choice = widget.start;

  void _set(ThemeChoice next) => setState(() => _choice = next);

  @override
  Widget build(BuildContext context) {
    final theme = _choice.theme(switch (_choice.mode) {
      ThemeMode.light => Brightness.light,
      ThemeMode.dark => Brightness.dark,
      ThemeMode.system => MediaQuery.platformBrightnessOf(context),
    });
    final parts = switch (widget.part) {
      LookPart.colours => _colours(),
      LookPart.text => _text(),
      LookPart.layout => _layout(),
      LookPart.terminal => _terminal(),
      null => const <Widget>[],
    };
    // The whole sheet wears the choice, so it can be judged before it is saved.
    return Theme(
      data: theme,
      child: Builder(
        builder: (context) => Material(
          color: context.c.raised,
          child: SheetBody(
            title: widget.title,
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
                widget.save,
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
              spacing: Gap.m,
              children: [
                if (widget.part == LookPart.terminal || widget.part == null) TerminalPreview(_choice),
                if (widget.part != LookPart.terminal) ThemePreview(look: _choice),
                ...parts,
              ],
            ),
          ),
        ),
      ),
    );
  }

  static List<Option<T>> _options<T extends Enum>(List<T> all, String Function(T) label) => [
    for (final v in all) Option(v, label(v)),
  ];

  Widget _switch(String label, String help, bool value, ValueChanged<bool> onChanged) => AppSection(
    child: AppSwitchRow(label: label, help: help, value: value, onChanged: onChanged),
  );

  List<Widget> _colours() => [
    AppSection(
      title: 'Theme',
      child: AppSegmented<ThemeMode>(
        options: _modes,
        value: _choice.mode,
        onChanged: (mode) => _set(_choice.copyWith(mode: mode)),
      ),
    ),
    _accents(),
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
    _switch(
      'Strong contrast',
      'Darker letters and clearer lines.',
      _choice.strong,
      (v) => _set(_choice.copyWith(strong: v)),
    ),
  ];

  List<Widget> _text() => [
    AppSection(
      title: 'Size',
      subtitle: textSizeLabel(_choice.textSize),
      child: _SizeSteps(_choice.textSize, (v) => _set(_choice.copyWith(textSize: v))),
    ),
    AppSection(
      title: 'Font',
      padded: false,
      child: AppRows(
        children: [
          for (final f in AppFont.values)
            _FontRow(
              f.label,
              f.family,
              help: f.help,
              selected: f == _choice.font,
              onTap: () => _set(_choice.copyWith(font: f)),
            ),
        ],
      ),
    ),
    AppSection(
      title: 'Logs and code',
      padded: false,
      child: AppRows(
        children: [
          for (final f in CodeFont.values)
            _FontRow(
              f.label,
              f.family,
              help: 'GET /health 200 OK 0O 1lI',
              code: true,
              selected: f == _choice.codeFont,
              onTap: () => _set(_choice.copyWith(codeFont: f)),
            ),
        ],
      ),
    ),
  ];

  List<Widget> _layout() => [
    AppSection(
      title: 'Spacing',
      child: AppSegmented<Spacing>(
        options: _options(Spacing.values, (s) => s.label),
        value: _choice.spacing,
        onChanged: (v) => _set(_choice.copyWith(spacing: v)),
      ),
    ),
    AppSection(
      title: 'Corners',
      child: AppSegmented<Corners>(
        options: _options(Corners.values, (s) => s.label),
        value: _choice.corners,
        onChanged: (v) => _set(_choice.copyWith(corners: v)),
      ),
    ),
    _switch(
      'Name in the bottom bar',
      'The open tab says what it is.',
      _choice.tabNames,
      (v) => _set(_choice.copyWith(tabNames: v)),
    ),
    _switch('Less motion', 'Pages change at once.', _choice.still, (v) => _set(_choice.copyWith(still: v))),
  ];

  List<Widget> _terminal() => [
    AppSection(
      title: 'Terminal colours',
      padded: false,
      child: AppRows(
        children: [
          for (final t in TerminalColors.values)
            _TerminalRow(
              t,
              selected: t == _choice.terminal,
              onTap: () => _set(_choice.copyWith(terminal: t)),
            ),
        ],
      ),
    ),
  ];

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

/// From small to large, in steps.
class _SizeSteps extends StatelessWidget {
  const _SizeSteps(this.size, this.onChanged);
  final double size;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    const all = ThemeChoice.textSizes;
    final c = context.c, at = all.indexOf(size);
    Widget letter(double size) => ExcludeSemantics(
      child: Text(
        'A',
        textScaler: TextScaler.noScaling,
        style: context.t.title.copyWith(fontSize: size),
      ),
    );
    return Row(
      children: [
        letter(13),
        Expanded(
          child: SliderTheme(
            data: SliderThemeData(
              trackHeight: 4,
              activeTrackColor: c.accentText,
              inactiveTrackColor: c.controlBorder,
              thumbColor: c.accentText,
              overlayColor: c.accentTint,
              activeTickMarkColor: c.raised,
              inactiveTickMarkColor: c.fgFaint,
            ),
            child: Slider(
              value: at.toDouble(),
              max: all.length - 1,
              divisions: all.length - 1,
              semanticFormatterCallback: (v) => textSizeLabel(all[v.round()]),
              onChanged: (v) => onChanged(all[v.round()]),
            ),
          ),
        ),
        letter(23),
      ],
    );
  }
}

/// A font, written in itself.
class _FontRow extends StatelessWidget {
  const _FontRow(
    this.name,
    this.family, {
    required this.help,
    this.code = false,
    required this.selected,
    required this.onTap,
  });
  final String name, help;
  final String? family;
  final bool code, selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Not merged with the style of the app, which would bring its font along.
                  Text(
                    name,
                    style: TextStyle(
                      inherit: false,
                      fontFamily: family ?? 'Roboto',
                      fontSize: 16,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                      color: context.c.fg,
                      textBaseline: TextBaseline.alphabetic,
                    ),
                  ),
                  Text(help, style: context.t.caption.copyWith(fontFamily: code ? family : null)),
                ],
              ),
            ),
            if (selected) Icon(LucideIcons.check, size: 16, color: context.c.accentText),
          ],
        ),
      ),
    ),
  );
}

class _TerminalRow extends StatelessWidget {
  const _TerminalRow(this.set, {required this.selected, required this.onTap});
  final TerminalColors set;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.c, own = set.colors;
    final shown = own.isEmpty
        ? [c.terminalBg, c.success, c.warning, c.error, c.accentText]
        : [own[0], own[3], own[4], own[2], own[5]];
    return AppRow(
      title: set.label,
      leading: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
          decoration: BoxDecoration(
            color: shown.first,
            border: Border.all(color: c.controlBorder),
            borderRadius: context.look.round(7),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 3,
            children: [
              for (final x in shown.skip(1))
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: x, shape: BoxShape.circle),
                ),
            ],
          ),
        ),
      ),
      trailing: selected ? Icon(LucideIcons.check, size: 16, color: c.accentText) : null,
      chevron: false,
      onTap: onTap,
    );
  }
}
