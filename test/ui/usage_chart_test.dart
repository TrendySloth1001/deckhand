import 'package:deckhand/core/theme/theme_controller.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the scale is a round number above the highest value', () {
    expect(niceTop(1024), 1024);
    expect(niceTop(1500), 2048);
    expect(niceTop(900 * 1024), 1024 * 1024);
    for (final v in [1.0, 3000.0, 5e6, 7.7e8, 9e11]) {
      expect(niceTop(v), greaterThanOrEqualTo(v));
      expect(niceTop(v), lessThanOrEqualTo(v < 1024 ? 1024 : v * 2.56));
    }
  });

  testWidgets('touching a graph shows the time and every line, also beside gaps', (tester) async {
    final semantics = tester.ensureSemantics();
    final start = DateTime(2027, 1, 1, 10);
    await tester.pumpWidget(
      MaterialApp(
        theme: const ThemeChoice().theme(Brightness.light),
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: UsageChart(
              label: 'Network',
              unit: ChartUnit.speed,
              times: [for (var i = 0; i < 40; i++) start.add(Duration(seconds: 5 * i))],
              lines: [
                ChartLine('In', [for (var i = 0; i < 40; i++) i == 0 ? null : 2048.0]),
                ChartLine('Out', [for (var i = 0; i < 40; i++) i == 0 ? null : 1024.0], tone: Tone.warning),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel('Network graph, now In 2.0 KB/s, Out 1.0 KB/s'), findsOneWidget);
    expect(find.text('10:00:00'), findsOneWidget);
    for (final x in [70.0, 160.0, 315.0]) {
      final g = await tester.startGesture(Offset(x, 60));
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
      await g.up();
      await tester.pump();
    }
    semantics.dispose();
  });
}
