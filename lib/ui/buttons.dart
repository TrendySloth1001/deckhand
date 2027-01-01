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
  bool _focused = false;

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
          Flexible(child: Text(widget.label, maxLines: context.largeText ? null : 1, overflow: context.largeText ? null : TextOverflow.ellipsis, textAlign: TextAlign.center, style: _labelStyle(context).copyWith(color: fg))),
      ],
    );
    return Semantics(
      container: true,
      button: true,
      enabled: on,
      child: Opacity(
        opacity: on || busy ? 1 : 0.5,
        child: PressTarget(
          // Stays focused while it works, so a keyboard user keeps their place.
          enabled: on || busy,
          onPressed: on ? _press : null,
          onDown: (v) => setState(() => _down = v),
          onFocus: (v) => setState(() => _focused = v),
          // The visible button is 36 high; the area that can be touched is 44.
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 90),
              transform: Matrix4.translationValues(0, _down ? 1 : 0, 0),
              constraints: const BoxConstraints(minHeight: 36),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              foregroundDecoration: _focused ? focusRing(c) : null,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: context.look.round(Gap.radiusControl),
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

TextStyle _labelStyle(BuildContext context) =>
    TextStyle(fontFamily: context.look.sans, fontSize: 13.5, fontWeight: FontWeight.w500, height: 1.2);

/// The line around whatever a keyboard has selected.
BoxDecoration focusRing(AppColors c, {double radius = Gap.radiusControl}) => BoxDecoration(borderRadius: BorderRadius.circular(radius), border: Border.all(color: c.fg, width: 2));

/// Something to press: by touch, or with Tab and then Enter or Space on a keyboard.
class PressTarget extends StatelessWidget {
  const PressTarget({super.key, required this.onPressed, this.enabled = true, this.onDown, required this.onFocus, required this.child});

  /// Null while it can't be pressed.
  final VoidCallback? onPressed;

  /// False takes it out of the keyboard's order.
  final bool enabled;
  final ValueChanged<bool>? onDown;

  /// Called when the focus ring has to appear or go.
  final ValueChanged<bool> onFocus;
  final Widget child;

  @override
  Widget build(BuildContext context) => FocusableActionDetector(
        enabled: enabled,
        onShowFocusHighlight: onFocus,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            onPressed?.call();
            return null;
          }),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          onTapDown: onPressed == null ? null : (_) => onDown?.call(true),
          onTapUp: onPressed == null ? null : (_) => onDown?.call(false),
          onTapCancel: onPressed == null ? null : () => onDown?.call(false),
          child: child,
        ),
      );
}

/// True if each of [labels] fits on one line of [width].
bool labelsFit(BuildContext context, Iterable<String> labels, TextStyle style, double width) {
  final painter = TextPainter(textDirection: Directionality.of(context), textScaler: MediaQuery.textScalerOf(context), maxLines: 1);
  try {
    return labels.every((l) => (painter..text = TextSpan(text: l, style: style)..layout()).width <= width);
  } finally {
    painter.dispose();
  }
}

/// Buttons of equal width next to each other, or under each other when large letters don't fit.
class ButtonRow extends StatelessWidget {
  const ButtonRow({super.key, required this.buttons});
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final each = (box.maxWidth - 8 * (buttons.length - 1)) / buttons.length;
        // The sides and border of a button, and its icon if it has one.
        bool fits(AppButton b) => labelsFit(context, [b.label], _labelStyle(context), each - 26 - (b.icon != null ? 21 : 0) - (b.busy ? 22 : 0));
        if (context.largeText && !buttons.whereType<AppButton>().every(fits)) {
          return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: buttons);
        }
        return Row(children: [
          for (final (i, b) in buttons.indexed) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: b)],
        ]);
      });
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
        style: IconButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: context.look.round(Gap.radiusControl))),
        icon: Icon(icon),
      );
}
