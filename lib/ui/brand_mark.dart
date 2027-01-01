import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The app's own icon. tool/make_icon.py draws the same shapes for the home screen.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 64});
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * 0.24),
    child: SvgPicture.asset('assets/logo.svg', width: size, height: size, excludeFromSemantics: true),
  );
}
