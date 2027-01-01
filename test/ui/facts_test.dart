import 'package:deckhand/core/theme/theme_controller.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a short fact is on one line, and a long one goes under its name in full', (tester) async {
    const long = 'A description that is much too long to fit beside its name on a phone';
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: const ThemeChoice().theme(Brightness.light),
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: AppRows(
              children: [
                FactRow(LucideIcons.server, 'Server', 'main', onTap: () => opened++),
                const FactRow(LucideIcons.info, 'Description', long),
              ],
            ),
          ),
        ),
      ),
    );
    expect(tester.getCenter(find.text('Server')).dy, closeTo(tester.getCenter(find.text('main')).dy, 2));
    expect(tester.getTopLeft(find.text(long)).dy, greaterThan(tester.getBottomLeft(find.text('Description')).dy));
    await tester.tap(find.text('main'));
    expect(opened, 1);
  });
}
