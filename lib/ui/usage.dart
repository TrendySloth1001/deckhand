import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import 'status.dart';

/// Amber from 75%, red from 90%.
Tone usageTone(double? percent) => percent == null
    ? Tone.neutral
    : percent >= 90
        ? Tone.error
        : percent >= 75
            ? Tone.warning
            : Tone.accent;

/// A name, a figure and a thin bar.
class UsageBar extends StatelessWidget {
  const UsageBar({super.key, required this.label, required this.percent, required this.text});
  final String label;
  final double? percent;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final name = Text(label, style: context.t.caption);
    final figure = Text(text, overflow: context.largeText ? null : TextOverflow.ellipsis, style: context.t.dim.copyWith(color: c.fg, fontFeatures: const [FontFeature.tabularFigures()]));
    return Semantics(
      container: true,
      label: '$label, $text',
      excludeSemantics: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (context.largeText) ...[name, figure] else Row(children: [Expanded(child: name), Flexible(child: figure)]),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(minHeight: 5, value: ((percent ?? 0) / 100).clamp(0, 1), backgroundColor: c.selected, color: usageTone(percent).of(c)),
        ),
      ]),
    );
  }
}

/// A small line graph from 0 to 100%. Values are oldest first; null leaves a gap.
class UsageChart extends StatelessWidget {
  const UsageChart({super.key, required this.values, required this.label, this.height = 120});
  final List<double?> values;
  final String label;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    // The scale beside the graph grows with the text only as far as the graph has room for it.
    final scaler = MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4);
    return Semantics(
      container: true,
      label: '$label graph, now ${values.isEmpty || values.last == null ? 'unknown' : '${values.last!.round()} percent'}',
      excludeSemantics: true,
      child: SizedBox(
        height: height,
        child: LineChart(
          duration: Duration.zero,
          LineChartData(
            minY: 0,
            maxY: 100,
            minX: 0,
            maxX: (values.length < 30 ? 30 : values.length - 1).toDouble(),
            lineTouchData: const LineTouchData(enabled: false),
            borderData: FlBorderData(show: false),
            gridData: FlGridData(drawVerticalLine: false, horizontalInterval: 25, getDrawingHorizontalLine: (_) => FlLine(color: c.wellBorder, strokeWidth: 1)),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(),
              rightTitles: const AxisTitles(),
              bottomTitles: const AxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(showTitles: true, reservedSize: scaler.scale(10) * 3.4, interval: 50, getTitlesWidget: (v, _) => Text('${v.toInt()}%', softWrap: false, textScaler: scaler, style: context.t.caption.copyWith(fontSize: 10))),
              ),
            ),
            lineBarsData: [
              LineChartBarData(
                spots: [for (final (i, v) in values.indexed) v == null ? FlSpot.nullSpot : FlSpot(i.toDouble(), v.clamp(0, 100).toDouble())],
                color: c.accentText,
                barWidth: 1.6,
                dotData: const FlDotData(show: false),
                belowBarData: BarAreaData(show: true, color: c.accentTint),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
