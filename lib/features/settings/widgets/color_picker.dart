import 'package:flutter/material.dart';

import '../../../ui/ui.dart';
import 'color_slider.dart';

/// For example #6B16ED.
String hexOf(Color color) => '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

Color? colorFromHex(String text) {
  final digits = text.trim().replaceFirst('#', '');
  return RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(digits) ? Color(0xFF000000 | int.parse(digits, radix: 16)) : null;
}

/// Opens the picker. [onPicked] is called each time a colour is chosen, so the app changes behind it.
Future<void> showColorPicker(BuildContext context, {required Color color, required ValueChanged<Color> onPicked}) =>
    showAppSheet<void>(
      context,
      builder: (sheet) => SheetBody(
        title: 'Custom colour',
        buttons: [
          AppButton('Done', kind: ButtonKind.primary, expand: true, onPressed: () => Navigator.of(sheet).pop()),
        ],
        child: ColorPicker(color: color, onPicked: onPicked),
      ),
    );

class ColorPicker extends StatefulWidget {
  const ColorPicker({super.key, required this.color, required this.onPicked});
  final Color color;
  final ValueChanged<Color> onPicked;

  @override
  State<ColorPicker> createState() => _ColorPickerState();
}

class _ColorPickerState extends State<ColorPicker> {
  // Kept as hue, saturation and brightness: a grey or black would otherwise forget its hue.
  late HSVColor _color = HSVColor.fromColor(widget.color);
  late final _hex = TextEditingController(text: hexOf(widget.color));
  String? _error;

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _slide(HSVColor next) => setState(() {
    _color = next;
    _hex.text = hexOf(next.toColor());
    _error = null;
  });

  void _done() => widget.onPicked(_color.toColor());

  void _type(String text) {
    final typed = colorFromHex(text);
    setState(() {
      _error = typed == null ? 'Use six digits or letters A to F, like #2563EB.' : null;
      if (typed != null) _color = HSVColor.fromColor(typed);
    });
    if (typed != null) widget.onPicked(typed);
  }

  @override
  Widget build(BuildContext context) {
    String percent(double v) => '${(v * 100).round()}%';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: 'Chosen colour',
          child: Container(
            height: Gap.touch,
            decoration: BoxDecoration(
              color: _color.toColor(),
              border: Border.all(color: context.c.controlBorder),
              borderRadius: BorderRadius.circular(Gap.radiusControl),
            ),
          ),
        ),
        const SizedBox(height: Gap.m),
        ColorSlider(
          label: 'Hue',
          valueText: (v) => '${(v * 360).round()}°',
          value: _color.hue / 360,
          colors: [for (var h = 0; h <= 360; h += 60) HSVColor.fromAHSV(1, h.toDouble(), 1, 1).toColor()],
          onChanged: (v) => _slide(_color.withHue(v * 360)),
          onDone: _done,
        ),
        ColorSlider(
          label: 'Saturation',
          valueText: percent,
          value: _color.saturation,
          colors: [_color.withSaturation(0).toColor(), _color.withSaturation(1).toColor()],
          onChanged: (v) => _slide(_color.withSaturation(v)),
          onDone: _done,
        ),
        ColorSlider(
          label: 'Brightness',
          valueText: percent,
          value: _color.value,
          colors: [_color.withValue(0).toColor(), _color.withValue(1).toColor()],
          onChanged: (v) => _slide(_color.withValue(v)),
          onDone: _done,
        ),
        const SizedBox(height: Gap.s),
        AppTextField(
          label: 'Hex',
          controller: _hex,
          code: true,
          error: _error,
          help: 'Text and icons use a lighter or darker shade when this one would be hard to read.',
          onChanged: _type,
        ),
      ],
    );
  }
}
