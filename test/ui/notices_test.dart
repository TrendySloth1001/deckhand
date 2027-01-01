import 'package:deckhand/core/theme/theme_controller.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Counter extends StatefulWidget {
  const _Counter();
  static int made = 0;
  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  @override
  void initState() {
    super.initState();
    _Counter.made++;
  }

  @override
  Widget build(BuildContext context) => const Text('section');
}

void main() {
  testWidgets('a warning that comes and goes does not rebuild the sections under it', (tester) async {
    Future<void> show(List<Widget> notices) => tester.pumpWidget(
      MaterialApp(
        theme: const ThemeChoice().theme(Brightness.light),
        home: AppPage(title: 'Page', notices: notices, children: const [_Counter(), Text('second')]),
      ),
    );
    await show(const []);
    await show(const [Text('offline')]);
    expect(find.text('offline'), findsOneWidget);
    await show(const []);
    expect(find.text('second'), findsOneWidget);
    expect(_Counter.made, 1);
  });

  testWidgets('a notice shows when there is nothing under it yet', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: const ThemeChoice().theme(Brightness.light),
        home: const AppPage(title: 'Page', notices: [Text('loading')], children: []),
      ),
    );
    expect(find.text('loading'), findsOneWidget);
  });
}
