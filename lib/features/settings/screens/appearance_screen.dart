import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/home_layout.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../ui/ui.dart';
import '../widgets/color_picker.dart';
import '../widgets/home_form.dart';
import '../widgets/looks.dart';
import '../widgets/swatches.dart';
import '../widgets/theme_form.dart';
import '../widgets/theme_preview.dart';

/// How the app looks now, part by part. Each part has its own Edit button.
class AppearanceScreen extends ConsumerWidget {
  const AppearanceScreen({super.key});

  void _keep(BuildContext context, WidgetRef ref, ThemeChoice? chosen) {
    if (chosen == null) return;
    ref.read(themeProvider.notifier).set(chosen);
    if (context.mounted) toast(context, 'Saved', tone: Tone.success);
  }

  Future<void> _home(BuildContext context, WidgetRef ref) async {
    final chosen = await editHome(context, ref.read(homeLayoutProvider));
    if (chosen == null) return;
    ref.read(homeLayoutProvider.notifier).set(chosen);
    if (context.mounted) toast(context, 'Saved', tone: Tone.success);
  }

  Future<void> _reset(BuildContext context, WidgetRef ref) async {
    final ok = await confirmAction(
      context,
      title: 'Go back to the usual look?',
      text: 'Colours, text, layout, terminal and the home screen go back to how they came.',
      button: 'Reset',
    );
    if (ok == null) return;
    ref.read(themeProvider.notifier).set(const ThemeChoice());
    ref.read(homeLayoutProvider.notifier).set(const HomeLayout());
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(themeProvider), home = ref.watch(homeLayoutProvider);
    final accent = now.accentId == 'custom'
        ? 'Custom ${hexOf(now.customColor)}'
        : accents.firstWhere((a) => a.id == now.accentId, orElse: () => accents.first).name;
    Widget edit(Future<void> Function() go) => AppButton(
      'Edit',
      icon: LucideIcons.pencil,
      onPressed: () {
        go();
        return null;
      },
    );
    Widget part(LookPart p, List<Widget> rows) => AppSection(
      title: p.label,
      padded: false,
      actions: [
        edit(() async {
          final chosen = await editLook(context, p, ref.read(themeProvider));
          if (context.mounted) _keep(context, ref, chosen);
        }),
      ],
      child: AppRows(children: rows),
    );
    return AppPage(
      title: 'Appearance',
      subtitle: const Text('Only on this phone'),
      narrow: true,
      actions: [
        if (now != const ThemeChoice() || home != const HomeLayout())
          AppIconButton(LucideIcons.rotateCcw, label: 'Reset', onPressed: () => _reset(context, ref)),
      ],
      children: [
        const ThemePreview(),
        AppSection(
          title: 'Ready-made looks',
          padded: false,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                for (final (name, about, look) in looks)
                  _LookCard(
                    name,
                    about,
                    look,
                    selected: now == look,
                    onTap: () async {
                      final chosen = await tryLook(context, name, look);
                      if (context.mounted) _keep(context, ref, chosen);
                    },
                  ),
              ],
            ),
          ),
        ),
        part(LookPart.colours, [
          FactRow(LucideIcons.sunMoon, 'Theme', themeModeLabel(now.mode)),
          _AccentRow(now.accent, accent),
          FactRow(LucideIcons.layers, 'Surfaces', now.surface.label),
          FactRow(LucideIcons.contrast, 'Contrast', now.strong ? 'Strong' : 'Normal'),
        ]),
        part(LookPart.text, [
          FactRow(LucideIcons.aLargeSmall, 'Size', textSizeLabel(now.textSize)),
          FactRow(LucideIcons.type, 'Font', now.font.label),
          FactRow(LucideIcons.code, 'Logs and code', now.codeFont.label),
        ]),
        part(LookPart.layout, [
          FactRow(LucideIcons.rows3, 'Spacing', now.spacing.label),
          FactRow(LucideIcons.squareRoundCorner, 'Corners', now.corners.label),
          FactRow(LucideIcons.panelBottom, 'Bottom bar', now.tabNames ? 'Names the open tab' : 'Icons only'),
          FactRow(LucideIcons.zap, 'Motion', now.still ? 'Less' : 'Normal'),
        ]),
        part(LookPart.terminal, [FactRow(LucideIcons.terminal, 'Terminal colours', now.terminal.label)]),
        AppSection(
          title: 'Home screen',
          padded: false,
          actions: [edit(() => _home(context, ref))],
          child: AppRows(
            children: [
              for (final p in home.order)
                FactRow(
                  switch (p) {
                    HomePart.apps => LucideIcons.layoutGrid,
                    HomePart.servers => LucideIcons.server,
                    HomePart.projects => LucideIcons.folder,
                    HomePart.recent => LucideIcons.rocket,
                  },
                  p.label,
                  home.hidden.contains(p) ? 'Hidden' : 'Shown',
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Like a [FactRow], with the colour itself.
class _AccentRow extends StatelessWidget {
  const _AccentRow(this.color, this.name);
  final Color color;
  final String name;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.centerRight,
    children: [
      Padding(padding: const EdgeInsets.only(right: 22), child: FactRow(LucideIcons.palette, 'Accent colour', name)),
      Padding(padding: const EdgeInsets.only(right: 12), child: ColorDot(color)),
    ],
  );
}

/// A ready-made look as a small picture of the app.
class _LookCard extends StatelessWidget {
  const _LookCard(this.name, this.about, this.look, {required this.selected, required this.onTap});
  final String name, about;
  final ThemeChoice look;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final page = context.c;
    final brightness = switch (look.mode) {
      ThemeMode.light => Brightness.light,
      ThemeMode.dark => Brightness.dark,
      ThemeMode.system => page.dark ? Brightness.dark : Brightness.light,
    };
    final c = AppColors.from(accent: look.accent, brightness: brightness, surface: look.surface, strong: look.strong);
    final own = AppLook(corners: look.corners);
    Widget bar(Color color, double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(color: color, borderRadius: own.round(3)),
    );
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: '$name. $about',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        borderRadius: context.look.round(Gap.radiusCard),
        onTap: onTap,
        child: SizedBox(
          width: 128,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 84,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: c.app,
                  border: Border.all(color: selected ? page.accentText : page.controlBorder, width: selected ? 2 : 1),
                  borderRadius: context.look.round(Gap.radiusCard),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Aa',
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        fontFamily: look.font.family,
                        fontSize: 17,
                        height: 1.1,
                        fontWeight: FontWeight.w600,
                        color: c.fg,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          color: c.card,
                          border: Border.all(color: c.cardBorder),
                          borderRadius: own.round(7),
                        ),
                        child: Row(children: [bar(c.fgFaint, 34, 5), const Spacer(), bar(c.accent, 24, 13)]),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(name, style: context.t.body.copyWith(fontWeight: FontWeight.w500)),
                  ),
                  if (selected) Icon(LucideIcons.check, size: 15, color: page.accentText),
                ],
              ),
              Text(about, style: context.t.caption),
            ],
          ),
        ),
      ),
    );
  }
}
