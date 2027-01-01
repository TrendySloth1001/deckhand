import 'package:flutter/material.dart';

import '../../../ui/ui.dart';

/// Real components in the chosen theme, named as an example because they can't be tapped.
class ThemePreview extends StatelessWidget {
  const ThemePreview({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Example of the theme',
    child: ExcludeSemantics(
      child: ExcludeFocus(
        child: IgnorePointer(
          child: AppSection(
            title: 'Example',
            subtitle: 'To see the colours. Nothing here can be tapped.',
            padded: false,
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
                  child: AppSwitchRow(label: 'Example switch', value: true, onChanged: (_) {}),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.m, vertical: Gap.s),
                  child: Wrap(
                    spacing: Gap.s,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      AppButton('Main button', kind: ButtonKind.primary, onPressed: () => null),
                      AppButton('Button', onPressed: () => null),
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
