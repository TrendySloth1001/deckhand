import 'package:flutter/material.dart';

import '../../../ui/ui.dart';

/// Real components in the chosen theme. Only to look at: it can't be tapped.
class ThemePreview extends StatelessWidget {
  const ThemePreview({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Preview of the theme',
    child: ExcludeSemantics(
      child: ExcludeFocus(
        child: IgnorePointer(
          child: AppSection(
            title: 'Preview',
            padded: false,
            actions: [AppButton('Edit', icon: LucideIcons.pencil, onPressed: () => null)],
            child: AppRows(
              children: [
                AppRow(
                  leading: const RowIcon(LucideIcons.layers),
                  title: 'Example app',
                  subtitle: const Text('example.com'),
                  trailing: StatusBadge.text('Running', Tone.success),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.m),
                  child: AppSwitchRow(label: 'Auto deploy', value: true, onChanged: (_) {}),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.m, vertical: Gap.s),
                  child: Wrap(
                    spacing: Gap.s,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      AppButton('Deploy', kind: ButtonKind.primary, onPressed: () => null),
                      AppButton('Restart', onPressed: () => null),
                      StatusBadge.text('In progress', Tone.accent),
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
}
