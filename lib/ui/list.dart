import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import 'buttons.dart';

/// A row in a list. Put several in an [AppRows] inside `AppSection(padded: false)`.
class AppRow extends StatelessWidget {
  const AppRow({super.key, required this.title, this.subtitle, this.leading, this.trailing, this.onTap, this.onLongPress, this.chevron});
  final String title;
  final Widget? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Shown by default when the row can be tapped.
  final bool? chevron;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    // With large letters there is no room beside the title, so words and badges move under it. A lone icon stays.
    final below = trailing != null && context.largeText && width < 600 && !_onlyIcons(trailing!);
    final row = InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: context.look.height(52)),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: context.look.space(9)),
          child: Row(children: [
            if (leading != null) ...[leading!, const SizedBox(width: 10)],
            Expanded(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, maxLines: context.largeText ? null : 2, overflow: context.largeText ? null : TextOverflow.ellipsis, style: context.t.body.copyWith(fontWeight: FontWeight.w500)),
                if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 2), child: DefaultTextStyle.merge(style: context.t.caption, child: subtitle!)),
                if (below) Padding(padding: const EdgeInsets.only(top: 4), child: trailing!),
              ]),
            ),
            if (trailing != null && !below) ...[
              const SizedBox(width: 8),
              Flexible(flex: 0, child: ConstrainedBox(constraints: BoxConstraints(maxWidth: width * 0.42), child: trailing!)),
            ],
            if (chevron ?? onTap != null) Padding(padding: const EdgeInsets.only(left: 4), child: Icon(Icons.chevron_right, size: 17, color: context.c.fgFaint)),
          ]),
        ),
      ),
    );
    return Semantics(container: true, button: onTap == null ? null : true, child: row);
  }
}

bool _onlyIcons(Widget w) => switch (w) {
      Icon() || IconButton() || AppIconButton() => true,
      Row(:final children) => children.every(_onlyIcons),
      _ => false,
    };

/// Rows with a hairline between them.
class AppRows extends StatelessWidget {
  const AppRows({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, w) in children.indexed) ...[if (i > 0) Divider(height: 1, thickness: 1, color: context.c.wellBorder), w],
        ]),
      );
}

/// A square tile with an icon, at the start of a row.
class RowIcon extends StatelessWidget {
  const RowIcon(this.icon, {super.key, this.color});
  final IconData icon;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(color: c.control, border: Border.all(color: c.controlBorder), borderRadius: context.look.round(8)),
      child: Icon(icon, size: 16, color: color ?? c.fgDim),
    );
  }
}
