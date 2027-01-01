import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme_controller.dart';
import '../../../ui/ui.dart';

/// Real components in the chosen theme, named as an example because they can't be tapped.
class ThemePreview extends StatelessWidget {
  const ThemePreview({super.key, this.look});

  /// Brings its text size along. Without it, the one in use already applies.
  final ThemeChoice? look;

  @override
  Widget build(BuildContext context) {
    final example = Semantics(
      label: 'Example of the theme',
      child: ExcludeSemantics(
        child: ExcludeFocus(
          child: IgnorePointer(
            child: AppSection(
              title: 'Preview',
              padded: false,
              child: AppRows(
                children: [
                  AppRow(
                    leading: const RowIcon(LucideIcons.layers),
                    title: 'Example app',
                    subtitle: const Text('example.com'),
                    trailing: StatusBadge.text('Running', Tone.success),
                  ),
                  const FactRow(LucideIcons.gitBranch, 'Branch', 'main'),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: Gap.m, vertical: context.look.space(Gap.s)),
                    child: Wrap(
                      spacing: Gap.s,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        AppButton('Deploy', kind: ButtonKind.primary, onPressed: () => null),
                        AppButton('Restart', onPressed: () => null),
                        Text('a1b2c3d', style: context.t.code),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final look = this.look;
    if (look == null) return example;
    // The page around it has the size in use. What the phone itself asks for stays.
    final scaler = MediaQuery.textScalerOf(context);
    return Consumer(
      builder: (context, ref, _) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scaler.scale(14) / 14 / ref.watch(themeProvider).textSize * look.textSize),
        ),
        child: example,
      ),
    );
  }
}

/// A few lines in the colours and letters of the terminal.
class TerminalPreview extends StatelessWidget {
  const TerminalPreview(this.look, {super.key});
  final ThemeChoice look;

  @override
  Widget build(BuildContext context) {
    final c = context.c, own = look.terminal.colors;
    final dark = AppColors.from(accent: c.accent, brightness: Brightness.dark);
    final [bg, fg, red, green, yellow, blue, _, _, grey] = own.isEmpty
        ? [
            c.terminalBg,
            dark.fg,
            dark.error,
            dark.success,
            dark.warning,
            dark.accentText,
            dark.fg,
            dark.fg,
            dark.fgFaint,
          ]
        : own;
    TextSpan say(String text, Color color) => TextSpan(
      text: text,
      style: TextStyle(color: color),
    );
    return Semantics(
      label: 'Example of the terminal',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: bg,
            border: Border.all(color: c.cardBorder),
            borderRadius: context.look.round(Gap.radiusCard),
          ),
          child: Text.rich(
            TextSpan(
              children: [
                say('deploy@server', green),
                say(':~\$ ', fg),
                say('docker ps\n', fg),
                say('# 3 containers\n', grey),
                say('web     ', blue),
                say('running\n', green),
                say('worker  ', blue),
                say('restarting\n', yellow),
                say('old     ', blue),
                say('exited', red),
              ],
            ),
            style: context.t.code,
          ),
        ),
      ),
    );
  }
}
