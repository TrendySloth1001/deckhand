import 'dart:math';

import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

List<LogLine> mixed(int from, int to) {
  final random = Random(from);
  return [for (var i = from; i < to; i++) LogLine('line $i ${'word ' * random.nextInt(60)}end')];
}

Finder line(int i) => find.textContaining(RegExp('^line $i ')).hitTestable(at: const Alignment(-1, 0.9));

void main() {
  testWidgets('opens 20,000 lines of mixed length at the newest one, quickly', (tester) async {
    await show(tester, const LogView(lines: [LogLine('warm up')]));
    final lines = mixed(0, 20000);
    final clock = Stopwatch()..start();
    await show(tester, LogView(key: UniqueKey(), lines: lines));
    await tester.pump();
    final opened = clock.elapsedMilliseconds;
    expect(line(19999), findsOneWidget);
    expect(tester.getBottomLeft(find.byType(LogView)).dy - tester.getBottomLeft(line(19999)).dy, closeTo(8, 1));
    expect(find.text('Latest'), findsNothing);

    // Back to the newest from far up is just as quick.
    final list = tester.widget<ListView>(find.byType(ListView));
    await tester.drag(find.byType(ListView), const Offset(0, 6000));
    await tester.pump();
    expect(list.controller!.offset, greaterThan(5000));
    expect(line(19999), findsNothing);
    clock.reset();
    await tester.tap(find.text('Latest'));
    await tester.pump();
    await tester.pump();
    final returned = clock.elapsedMilliseconds;
    expect(line(19999), findsOneWidget);
    expect(find.text('Latest'), findsNothing);
    debugPrint('20,000 lines: opened in $opened ms, back to the newest in $returned ms');
    expect(opened, lessThan(2000));
    expect(returned, lessThan(2000));
  });

  testWidgets('opens at the end when the later lines are longer', (tester) async {
    await show(tester, LogView(lines: [
      for (var i = 0; i < 100; i++) LogLine('line $i short'),
      for (var i = 100; i < 200; i++) LogLine('line $i ${'much longer ' * 20}'),
    ]));
    await tester.pump();
    expect(line(199), findsOneWidget);
  });

  testWidgets('follows new lines at the end, and holds still while someone reads', (tester) async {
    await show(tester, LogView(lines: mixed(0, 300)));
    final grown = [...mixed(0, 300), ...mixed(300, 305)];
    await show(tester, LogView(lines: grown));
    expect(line(304), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, 1500));
    await tester.pump();
    final seen = tester.widgetList<Text>(find.byType(Text).hitTestable()).map((t) => t.textSpan?.toPlainText()).toList();
    expect(find.text('Latest'), findsOneWidget);

    // Five more lines, and the first fifty have dropped off, as when the last N lines are loaded.
    await show(tester, LogView(lines: [...grown.skip(50), ...mixed(305, 310)]));
    await tester.pump();
    expect(tester.widgetList<Text>(find.byType(Text).hitTestable()).map((t) => t.textSpan?.toPlainText()).toList(), seen);

    await tester.tap(find.text('Latest'));
    await tester.pump();
    expect(line(309), findsOneWidget);
  });

  testWidgets('shows other lines at once while reading, such as debug lines', (tester) async {
    await show(tester, LogView(lines: [for (var i = 0; i < 300; i++) LogLine('line $i end')]));
    await tester.drag(find.byType(ListView), const Offset(0, 800));
    await tester.pump();
    await show(tester, LogView(lines: [for (var i = 0; i < 300; i++) ...[LogLine('line $i end'), const LogLine('debug')]]));
    await tester.pump();
    expect(find.text('debug', findRichText: true), findsWidgets);
  });

  testWidgets('a short log starts at the top', (tester) async {
    await show(tester, LogView(lines: mixed(0, 2)));
    expect(tester.getTopLeft(line(0)).dy, 8);
  });

  testWidgets('a search shows its newest match', (tester) async {
    final lines = [for (var i = 0; i < 500; i++) LogLine('line $i ${i.isEven ? 'even' : 'odd'}')];
    await show(tester, LogView(lines: lines));
    await tester.drag(find.byType(ListView), const Offset(0, 3000));
    await tester.pump();
    await show(tester, LogView(lines: lines, query: 'EVEN'));
    await tester.pump();
    expect(line(498), findsOneWidget);
    expect(line(499), findsNothing);
  });
}
