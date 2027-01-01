import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_svg/flutter_svg.dart';

import 'logos.dart';

/// Draws [logo] small to see how it comes out. Null when nothing can be made out, because the picture is empty,
/// of one colour, or uses something this app can't draw. Otherwise the logo, marked when it is pale.
Future<Logo?> checkLogo(Logo logo) async {
  const side = 48;
  ui.Image? image;
  try {
    if (logo.isSvg) {
      final drawing = await vg.loadPicture(SvgBytesLoader(logo.bytes), null);
      final longest = drawing.size.longestSide;
      if (longest <= 0) return null;
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder)
        ..scale(side / longest)
        ..drawPicture(drawing.picture);
      final small = recorder.endRecording();
      image = await small.toImage(side, side);
      small.dispose();
      drawing.picture.dispose();
    } else {
      final codec = await ui.instantiateImageCodec(logo.bytes, targetWidth: side);
      image = (await codec.getNextFrame()).image;
      codec.dispose();
    }
    final data = await image.toByteData();
    if (data == null) return null;
    final seen = judge(data.buffer.asUint8List());
    return seen.plain ? null : Logo(logo.bytes, fills: logo.fills, pale: seen.pale);
  } catch (_) {
    return null;
  } finally {
    image?.dispose();
  }
}

/// Whether RGBA pixels are all of one colour, and whether they would mostly vanish on white.
({bool plain, bool pale}) judge(Uint8List rgba) {
  var solid = 0, white = 0, clear = 0;
  var low = 255.0, high = 0.0;
  final colours = <int>{};
  for (var i = 0; i + 3 < rgba.length; i += 4) {
    final a = rgba[i + 3];
    if (a < 32) clear++;
    if (a < 200) continue;
    solid++;
    final r = rgba[i], g = rgba[i + 1], b = rgba[i + 2];
    final light = 0.3 * r + 0.59 * g + 0.11 * b;
    if (light < low) low = light;
    if (light > high) high = light;
    if (r > 225 && g > 225 && b > 225) white++;
    colours.add((r >> 5) << 6 | (g >> 5) << 3 | b >> 5);
  }
  final pixels = rgba.length ~/ 4;
  final seeThrough = clear > pixels * 0.15;
  return (
    // A shape of one colour is fine when there is nothing around it. A full square of it says nothing.
    plain: solid < pixels * 0.01 || (!seeThrough && colours.length < 3 && high - low < 24),
    pale: seeThrough && white > solid * 0.6,
  );
}

/// The app's library leaves out a drawing inside a drawing, so those become groups that are moved and scaled.
Uint8List plainSvg(Uint8List bytes) {
  final text = utf8.decode(bytes, allowMalformed: true);
  final tags = RegExp(r'<svg\b[^>]*>|</svg\s*>').allMatches(text).toList();
  if (!text.trimLeft().startsWith('<') || tags.length < 3) return bytes;
  final out = StringBuffer();
  var at = 0, depth = 0;
  for (final tag in tags) {
    final t = tag[0]!, closes = t.startsWith('</');
    if (!closes && t.endsWith('/>')) continue;
    if (closes) depth--;
    out.write(text.substring(at, tag.start));
    out.write(
      depth == 0
          ? t
          : closes
          ? '</g>'
          : _group(t),
    );
    at = tag.end;
    if (!closes) depth++;
  }
  out.write(text.substring(at));
  return utf8.encode(out.toString());
}

String _group(String tag) {
  String? value(String name) => RegExp('\\s$name\\s*=\\s*["\']([^"\']*)["\']').firstMatch(tag)?[1];
  double? number(String name) => double.tryParse(value(name)?.replaceFirst('px', '') ?? '');
  final x = number('x') ?? 0, y = number('y') ?? 0;
  final box = [for (final n in (value('viewBox') ?? '').trim().split(RegExp(r'[\s,]+'))) ?double.tryParse(n)];
  final width = number('width'), height = number('height'), fill = value('fill');
  var move = 'translate($x $y)';
  if (box.length == 4 && box[2] > 0 && box[3] > 0 && width != null && height != null) {
    final across = width / box[2], down = height / box[3], scale = across < down ? across : down;
    // Centred in its space, which is what a browser does unless told otherwise.
    final left = x + (width - box[2] * scale) / 2 - box[0] * scale;
    final top = y + (height - box[3] * scale) / 2 - box[1] * scale;
    move = 'translate($left $top) scale($scale)';
  }
  return '<g transform="$move"${fill == null ? '' : ' fill="$fill"'}>';
}
