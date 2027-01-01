import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme_controller.dart';
import '../../../ui/ui.dart';
import '../widgets/color_picker.dart';
import '../widgets/rows.dart';
import '../widgets/theme_preview.dart';

class AppearanceScreen extends ConsumerWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final choice = ref.watch(themeProvider);
    final set = ref.read(themeProvider.notifier).set;
    return AppPage(
      title: 'Appearance',
      children: [
        AppGrid(
          minWidth: 420,
          children: [
            const ThemePreview(),
            AppSection(
              title: 'Theme',
              child: AppSegmented<ThemeMode>(
                options: const [
                  Option(ThemeMode.light, 'Light'),
                  Option(ThemeMode.dark, 'Dark'),
                  Option(ThemeMode.system, 'System'),
                ],
                value: choice.mode,
                onChanged: (mode) => set(choice.copyWith(mode: mode)),
              ),
            ),
            _Accents(choice, set),
            AppSection(
              title: 'Surfaces',
              padded: false,
              child: AppRows(
                children: [
                  for (final s in SurfaceStyle.values)
                    ChoiceRow(
                      title: s.label,
                      help: s.help,
                      selected: s == choice.surface,
                      onTap: () => set(choice.copyWith(surface: s)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Accents extends ConsumerWidget {
  const _Accents(this.choice, this.set);
  final ThemeChoice choice;
  final ValueChanged<ThemeChoice> set;

  void _pick(BuildContext context, WidgetRef ref) {
    set(choice.copyWith(accentId: 'custom'));
    showColorPicker(
      context,
      color: choice.customColor,
      onPicked: (color) => set(ref.read(themeProvider).copyWith(accentId: 'custom', customColor: color)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final custom = choice.accentId == 'custom';
    return AppSection(
      title: 'Accent colour',
      subtitle: custom ? 'Custom ${hexOf(choice.customColor)}' : null,
      actions: [if (custom) AppButton('Change', icon: LucideIcons.pipette, onPressed: () => _pick(context, ref))],
      child: Wrap(
        spacing: Gap.s,
        runSpacing: Gap.s,
        children: [
          for (final a in accents)
            _Swatch(
              a.name,
              a.color,
              selected: a.id == choice.accentId,
              onTap: () => set(choice.copyWith(accentId: a.id)),
            ),
          _Swatch('Custom', choice.customColor, selected: custom, onTap: () => _pick(context, ref)),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.name, this.color, {required this.selected, required this.onTap});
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
            Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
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
