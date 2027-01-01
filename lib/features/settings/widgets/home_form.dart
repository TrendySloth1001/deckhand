import 'package:flutter/material.dart';

import '../../../core/storage/home_layout.dart';
import '../../../ui/ui.dart';

/// Chooses what Home shows, and in which order. Null when nothing was saved.
Future<HomeLayout?> editHome(BuildContext context, HomeLayout now) =>
    showAppSheet<HomeLayout>(context, builder: (_) => _HomeForm(now));

class _HomeForm extends StatefulWidget {
  const _HomeForm(this.start);
  final HomeLayout start;

  @override
  State<_HomeForm> createState() => _HomeFormState();
}

class _HomeFormState extends State<_HomeForm> {
  late HomeLayout _layout = widget.start;

  @override
  Widget build(BuildContext context) => SheetBody(
    title: 'Edit home screen',
    subtitle: 'The overview at the top always stays.',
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
          Navigator.of(context).pop(_layout);
          return null;
        },
      ),
    ],
    child: AppSection(
      padded: false,
      child: AppRows(
        children: [
          for (final (i, p) in _layout.order.indexed)
            Padding(
              key: ValueKey(p),
              padding: const EdgeInsets.only(left: 2, right: 12),
              child: Row(
                children: [
                  AppIconButton(
                    LucideIcons.arrowUp,
                    label: 'Move ${p.label} up',
                    onPressed: i == 0 ? null : () => setState(() => _layout = _layout.move(p, -1)),
                  ),
                  AppIconButton(
                    LucideIcons.arrowDown,
                    label: 'Move ${p.label} down',
                    onPressed: i == _layout.order.length - 1
                        ? null
                        : () => setState(() => _layout = _layout.move(p, 1)),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: AppSwitchRow(
                      label: p.label,
                      help: p.help,
                      value: !_layout.hidden.contains(p),
                      onChanged: (_) => setState(() => _layout = _layout.toggle(p)),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}
