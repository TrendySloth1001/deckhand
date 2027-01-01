import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

enum ButtonKind { normal, primary, danger, ghost }

/// Coolify's button: a thin border with a slightly deeper bottom edge.
/// [onPressed] may return a Future; the button then shows a spinner and can't be pressed twice.
class AppButton extends StatefulWidget {
  const AppButton(this.label, {super.key, this.onPressed, this.icon, this.kind = ButtonKind.normal, this.expand = false, this.busy = false});

  final String label;
  final Object? Function()? onPressed;
  final IconData? icon;
  final ButtonKind kind;
  final bool expand;
  final bool busy;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  bool _running = false;
  bool _down = false;

  Future<void> _press() async {
    final r = widget.onPressed?.call();
    if (r is Future) {
      setState(() => _running = true);
      try {
        await r;
      } finally {
        if (mounted) setState(() => _running = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final busy = _running || widget.busy;
    final on = widget.onPressed != null && !busy;
    final (bg, border, depth, fg) = switch (widget.kind) {
      ButtonKind.primary => (c.accent, c.accent, c.accentDepth, c.onAccent),
      ButtonKind.danger => (c.error.withValues(alpha: c.dark ? 0.12 : 0.06), c.error.withValues(alpha: 0.35), c.error.withValues(alpha: 0.45), c.error),
      ButtonKind.ghost => (Colors.transparent, Colors.transparent, Colors.transparent, c.fgDim),
      ButtonKind.normal => (c.dark ? c.accentTint : c.control, c.dark ? c.accentBorder : c.controlBorder, c.dark ? c.accentBorder : const Color(0xFFCFCFCF), c.fg),
    };
    final content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (busy)
          Padding(padding: const EdgeInsets.only(right: 8), child: SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2, color: fg)))
        else if (widget.icon != null)
          Padding(padding: EdgeInsets.only(right: widget.label.isEmpty ? 0 : 6), child: Icon(widget.icon, size: 15, color: widget.kind == ButtonKind.normal && c.dark ? c.accentText : fg)),
        if (widget.label.isNotEmpty)
          Flexible(child: Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Geist', fontSize: 13.5, fontWeight: FontWeight.w500, height: 1.2, color: fg))),
      ],
    );
    return Semantics(
      container: true,
      button: true,
      enabled: on,
      child: Opacity(
        opacity: on || busy ? 1 : 0.5,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: on ? _press : null,
          onTapDown: on ? (_) => setState(() => _down = true) : null,
          onTapUp: on ? (_) => setState(() => _down = false) : null,
          onTapCancel: on ? () => setState(() => _down = false) : null,
          // The visible button is 36 high; the area that can be touched is 44.
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 90),
              transform: Matrix4.translationValues(0, _down ? 1 : 0, 0),
              constraints: const BoxConstraints(minHeight: 36),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(Gap.radiusControl),
                border: Border.all(color: border),
                boxShadow: !on && !busy || _down || widget.kind == ButtonKind.ghost || widget.kind == ButtonKind.danger || c.dark && widget.kind == ButtonKind.normal ? null : [BoxShadow(color: depth, offset: const Offset(0, 1))],
              ),
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}

class AppIconButton extends StatelessWidget {
  const AppIconButton(this.icon, {super.key, required this.label, this.onPressed, this.color, this.size = 18});

  final IconData icon;

  /// Said by a screen reader, and shown on a long press.
  final String label;
  final VoidCallback? onPressed;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: onPressed,
        tooltip: label,
        iconSize: size,
        constraints: const BoxConstraints(minWidth: Gap.touch, minHeight: Gap.touch),
        color: color ?? context.c.fgDim,
        disabledColor: context.c.fgFaint.withValues(alpha: 0.5),
        style: IconButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Gap.radiusControl))),
        icon: Icon(icon),
      );
}
