import 'package:flutter/material.dart';

import '../../../ui/ui.dart';

/// A bar that shows the colours it picks from. [value] runs from 0 to 1.
class ColorSlider extends StatelessWidget {
  const ColorSlider({
    super.key,
    required this.label,
    required this.valueText,
    required this.value,
    required this.colors,
    required this.onChanged,
    required this.onDone,
  });

  final String label;

  /// Words for a value, for example "40%".
  final String Function(double value) valueText;
  final double value;
  final List<Color> colors;

  /// While dragging.
  final ValueChanged<double> onChanged;

  /// Once let go.
  final VoidCallback onDone;

  static const _thumb = 24.0;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final more = (value + 0.05).clamp(0.0, 1.0), less = (value - 0.05).clamp(0.0, 1.0);
    void step(double v) {
      onChanged(v);
      onDone();
    }

    return Semantics(
      container: true,
      slider: true,
      label: label,
      value: valueText(value),
      increasedValue: valueText(more),
      decreasedValue: valueText(less),
      onIncrease: () => step(more),
      onDecrease: () => step(less),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: context.t.dim)),
              Text(valueText(value), style: context.t.caption),
            ],
          ),
          LayoutBuilder(
            builder: (context, box) {
              final room = box.maxWidth - _thumb;
              void pick(Offset at) => onChanged(((at.dx - _thumb / 2) / room).clamp(0.0, 1.0));
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => pick(d.localPosition),
                onTapUp: (_) => onDone(),
                onHorizontalDragUpdate: (d) => pick(d.localPosition),
                onHorizontalDragEnd: (_) => onDone(),
                child: SizedBox(
                  height: Gap.touch,
                  child: Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      Container(
                        height: 14,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: colors),
                          border: Border.all(color: c.controlBorder),
                          borderRadius: BorderRadius.circular(Gap.radiusControl),
                        ),
                      ),
                      Positioned(
                        left: value * room,
                        child: Container(
                          width: _thumb,
                          height: _thumb,
                          decoration: BoxDecoration(
                            color: c.raised,
                            shape: BoxShape.circle,
                            border: Border.all(color: c.fg, width: 2),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
