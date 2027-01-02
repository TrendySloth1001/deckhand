import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../ui/ui.dart';

/// The sign of Ask: a speech bubble with a compass in it. The needle searches while Claude works.
class AskMark extends StatefulWidget {
  const AskMark({super.key, this.size = 28, this.busy = false, this.plain = false});
  final double size;
  final bool busy;

  /// Only lines, for places such as a list.
  final bool plain;

  @override
  State<AskMark> createState() => _AskMarkState();
}

class _AskMarkState extends State<AskMark> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  void _move() {
    final go = widget.busy && !MediaQuery.disableAnimationsOf(context);
    if (go && !_a.isAnimating) _a.repeat();
    if (!go && _a.isAnimating) _a.reset();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _move();
  }

  @override
  void didUpdateWidget(AskMark old) {
    super.didUpdateWidget(old);
    _move();
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _MarkPainter(
            _a,
            fill: widget.plain ? null : c.accent,
            deep: c.accentDepth,
            line: widget.plain ? c.accentText : c.onAccent,
          ),
        ),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.turn, {required this.fill, required this.deep, required this.line}) : super(repaint: turn);
  final Animation<double> turn;
  final Color? fill;
  final Color deep, line;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 32);
    // The bubble: a circle whose lower left runs out into a tail.
    const middle = Offset(16, 15);
    final bubble = Path()
      ..addArc(Rect.fromCircle(center: middle, radius: 13), 2.55, 5.6)
      ..quadraticBezierTo(8.5, 29.5, 3.5, 30)
      ..quadraticBezierTo(6, 26.5, 5.2, 22.3)
      ..close();
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = line;
    if (fill != null) {
      canvas.drawPath(
        bubble,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [fill!, deep],
          ).createShader(const Rect.fromLTWH(3, 2, 26, 28)),
      );
    } else {
      canvas.drawPath(bubble, stroke);
    }
    // Four marks, as on a compass.
    final marks = Paint()
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..color = line.withValues(alpha: 0.55);
    for (var i = 0; i < 4; i++) {
      final d = Offset.fromDirection(i * math.pi / 2);
      canvas.drawLine(middle + d * 8.6, middle + d * 9.6, marks);
    }
    // It swings there and back, and settles to the north east.
    final t = turn.value * 2 * math.pi;
    canvas
      ..translate(middle.dx, middle.dy)
      ..rotate(math.pi / 4 + t + 0.5 * math.sin(2 * t));
    canvas.drawPath(
      Path()
        ..moveTo(0, -7.6)
        ..lineTo(2.6, 0)
        ..lineTo(-2.6, 0)
        ..close(),
      Paint()..color = line,
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, 7.6)
        ..lineTo(2.6, 0)
        ..lineTo(-2.6, 0)
        ..close(),
      Paint()..color = line.withValues(alpha: 0.45),
    );
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.fill != fill || old.deep != deep || old.line != line;
}
