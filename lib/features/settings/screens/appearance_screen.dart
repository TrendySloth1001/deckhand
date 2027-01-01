import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme_controller.dart';
import '../../../ui/ui.dart';
import '../widgets/color_picker.dart';
import '../widgets/swatches.dart';
import '../widgets/theme_form.dart';

/// How the app looks now, with one Edit button for all of it.
class AppearanceScreen extends ConsumerWidget {
  const AppearanceScreen({super.key});

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final chosen = await editTheme(context, ref.read(themeProvider));
    if (chosen == null) return;
    ref.read(themeProvider.notifier).set(chosen);
    if (context.mounted) toast(context, 'Saved', tone: Tone.success);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(themeProvider);
    final accent = now.accentId == 'custom'
        ? 'Custom ${hexOf(now.customColor)}'
        : accents.firstWhere((a) => a.id == now.accentId, orElse: () => accents.first).name;
    return AppPage(
      title: 'Appearance',
      narrow: true,
      children: [
        AppSection(
          title: 'Look',
          subtitle: 'Only on this phone',
          padded: false,
          actions: [
            AppButton(
              'Edit',
              icon: LucideIcons.pencil,
              onPressed: () {
                _edit(context, ref);
                return null;
              },
            ),
          ],
          child: AppRows(
            children: [
              DetailRow('Theme', themeModeLabel(now.mode)),
              DetailRow(
                'Accent colour',
                null,
                child: Row(
                  children: [
                    ColorDot(now.accent),
                    const SizedBox(width: Gap.s),
                    Flexible(child: Text(accent, style: context.t.body)),
                  ],
                ),
              ),
              DetailRow('Surfaces', now.surface.label, help: now.surface.help),
            ],
          ),
        ),
      ],
    );
  }
}
