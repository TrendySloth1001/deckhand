import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/format/format.dart';
import '../core/theme/app_colors.dart';
import 'status.dart';

/// One line in a [UsageChart]. Values are oldest first; null leaves a gap.
@immutable
class ChartLine {
  const ChartLine(this.name, this.values, {this.tone = Tone.accent});
  final String name;
  final List<double?> values;
  final Tone tone;
}

/// What the numbers in a [UsageChart] mean.
enum ChartUnit {
  /// Always drawn from 0 to 100.
  percent,

  /// The scale follows the highest value.
  memory,
  speed;

  String text(num? v) => switch (this) {
    percent => v == null ? '–' : '${v < 10 ? v.toStringAsFixed(1) : v.round()}%',
    memory => bytes(v),
    speed => v == null ? '–' : '${bytes(v)}/s',
  };
}

/// A round number at or above [v], so that the scale doesn't jump with every reading.
double niceTop(double v) {
  var unit = 1.0;
  while (v > unit * 1024) {
    unit *= 1024;
  }
  for (final step in const [1, 2, 4, 10, 20, 40, 100, 200, 400, 1024]) {
    if (v <= unit * step) return unit * step;
  }
  return unit * 1024;
}

/// Lines over time. Touching it shows the values at that moment.
class UsageChart extends StatelessWidget {
  const UsageChart({
    super.key,
    required this.label,
    required this.times,
    required this.lines,
    this.unit = ChartUnit.percent,
    this.height = 120,
  });
  final String label;

  /// When each value was read, oldest first.
  final List<DateTime> times;
  final List<ChartLine> lines;
  final ChartUnit unit;
  final double height;

  /// A new graph starts at the left of an empty window this long, instead of stretching two points across it.
  static const _shortest = 150.0;

  String get _now => [
    for (final l in lines)
      '${lines.length > 1 ? '${l.name} ' : ''}${switch (l.values.lastOrNull) {
        null => 'unknown',
        final v when unit == ChartUnit.percent => '${v.round()} percent',
        final v => unit.text(v),
      }}',
  ].join(', ');

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4);
    final small = context.t.caption.copyWith(fontSize: 10);
    final start = times.firstOrNull;
    double x(int i) => times[i].difference(start!).inMilliseconds / 1000;
    final length = times.length < 2 ? _shortest : math.max(_shortest, x(times.length - 1));
    final highest = [for (final l in lines) ...l.values.nonNulls].fold(0.0, math.max);
    final top = unit == ChartUnit.percent ? 100.0 : niceTop(math.max(1024, highest));
    final clock = DateFormat(length < 600 ? 'HH:mm:ss' : 'HH:mm');
    return Semantics(
      container: true,
      label: '$label graph, now ${lines.isEmpty ? 'unknown' : _now}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: height,
            child: LineChart(
              duration: Duration.zero,
              LineChartData(
                minY: 0,
                maxY: top,
                minX: 0,
                maxX: length,
                lineTouchData: LineTouchData(
                  enabled: times.isNotEmpty,
                  touchTooltipData: LineTouchTooltipData(
                    fitInsideHorizontally: true,
                    fitInsideVertically: true,
                    getTooltipColor: (_) => c.raised,
                    tooltipBorder: BorderSide(color: c.controlBorder),
                    getTooltipItems: (spots) => [
                      for (final (i, s) in spots.indexed)
                        LineTooltipItem(
                          '${i == 0 ? '${DateFormat('HH:mm:ss').format(times[s.spotIndex])}\n' : ''}'
                          '${lines.length > 1 ? '${lines[s.barIndex].name} ' : ''}${unit.text(lines[s.barIndex].values[s.spotIndex])}',
                          context.t.caption.copyWith(color: c.fg),
                        ),
                    ],
                  ),
                ),
                borderData: FlBorderData(show: false),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: top / 4,
                  getDrawingHorizontalLine: (_) => FlLine(color: c.wellBorder, strokeWidth: 1),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  bottomTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: scaler.scale(10) * (unit == ChartUnit.percent ? 3.4 : 5.6),
                      interval: top / 2,
                      getTitlesWidget: (v, _) => Text(
                        unit == ChartUnit.percent ? '${v.toInt()}%' : bytes(v),
                        softWrap: false,
                        textScaler: scaler,
                        style: small,
                      ),
                    ),
                  ),
                ),
                lineBarsData: [
                  for (final l in lines)
                    LineChartBarData(
                      spots: [
                        for (final (i, v) in l.values.indexed)
                          v == null ? FlSpot.nullSpot : FlSpot(x(i), v.clamp(0, top).toDouble()),
                      ],
                      color: l.tone == Tone.accent ? c.accentText : l.tone.of(c),
                      barWidth: 1.6,
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(show: lines.length == 1, color: c.accentTint),
                    ),
                ],
              ),
            ),
          ),
          if (start != null && times.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final t in [start, start.add(Duration(seconds: length.round()))])
                    Flexible(
                      child: Text(clock.format(t), textScaler: scaler, style: small),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// A graph under its name. With several lines, each gets its colour and its value of this moment.
class ChartBlock extends StatelessWidget {
  const ChartBlock(this.title, this.chart, {super.key});
  final String title;
  final UsageChart chart;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 12,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Text(title, style: context.t.caption),
          if (chart.lines.length > 1)
            for (final l in chart.lines)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  StatusDot(l.tone),
                  const SizedBox(width: 5),
                  Text('${l.name} ${chart.unit.text(l.values.lastOrNull)}', style: context.t.caption),
                ],
              ),
        ],
      ),
      const SizedBox(height: 6),
      chart,
    ],
  );
}

/// A tiny line from 0 to 100% without a scale, for a row in a list. The figure beside it says the same in words.
class Sparkline extends StatelessWidget {
  const Sparkline(this.values, {super.key, this.height = 22});
  final List<double?> values;
  final double height;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _SparkPainter(values, context.c.accentText)),
    ),
  );
}

class _SparkPainter extends CustomPainter {
  const _SparkPainter(this.values, this.color);
  final List<double?> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final path = Path(), step = size.width / (values.length - 1);
    var drawing = false;
    for (final (i, v) in values.indexed) {
      if (v == null) {
        drawing = false;
        continue;
      }
      final at = Offset(i * step, 1 + (size.height - 2) * (1 - v.clamp(0, 100) / 100));
      drawing ? path.lineTo(at.dx, at.dy) : path.moveTo(at.dx, at.dy);
      drawing = true;
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old.values != values || old.color != color;
}
