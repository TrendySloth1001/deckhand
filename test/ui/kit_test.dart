import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const _small = Size(320, 640);

/// Whether any line of [text] was cut off or broken inside a word.
void expectWhole(WidgetTester tester, String text) {
  final p = tester.renderObject<RenderParagraph>(find.descendant(of: find.text(text), matching: find.byType(RichText)));
  expect(p.didExceedMaxLines, isFalse, reason: '"$text" is cut off');
  final longest = text.split(' ').map((w) {
    final t = TextPainter(text: TextSpan(text: w, style: p.text.style), textDirection: TextDirection.ltr, textScaler: p.textScaler)..layout();
    return t.width;
  }).reduce((a, b) => a > b ? a : b);
  expect(p.size.width + 0.5, greaterThanOrEqualTo(longest), reason: '"$text" is broken inside a word');
}

void main() {
  group('large text at 320 px', () {
    for (final (title, buttons) in [
      ('Schedule', ['Run now', 'Edit']),
      ('shop.example.com', ['Create record']),
      ('Configuration', ['Edit']),
      ('Vulnerabilities', ['Scan now']),
    ]) {
      testWidgets('the section title "$title" keeps its room', (tester) async {
        await show(tester, AppSection(title: title, actions: [for (final b in buttons) AppButton(b, onPressed: () => null)], child: const Text('x')), size: _small, textScale: 2);
        expectWhole(tester, title);
        expect(tester.getTopLeft(find.text(buttons.first)).dy, greaterThan(tester.getBottomLeft(find.text(title)).dy - 1));
      });
    }

    testWidgets('nothing is cut off', (tester) async {
      await show(
        tester,
        ListView(children: [
          const AppRow(title: 'Update openssl from 3.0.11 to 3.0.15 and then restart it'),
          AppButton('Validate and install', icon: LucideIcons.check, onPressed: () => null),
          const UsageBar(label: 'Memory', percent: 50, text: '1.9 GB of 3.8 GB'),
          AppSegmented<int>(options: const [Option(1, 'Production'), Option(2, 'Preview'), Option(3, 'Both')], value: 1, onChanged: (_) {}),
          UsageChart(label: 'CPU', times: [DateTime(2027), DateTime(2027, 1, 1, 0, 1)], lines: const [ChartLine('CPU', [1, 2])]),
        ]),
        size: _small,
        textScale: 2,
      );
      for (final t in ['Update openssl from 3.0.11 to 3.0.15 and then restart it', 'Validate and install', '1.9 GB of 3.8 GB', 'Production', 'Preview', '100%']) {
        expectWhole(tester, t);
      }
      expect(tester.getTopLeft(find.text('Preview')).dy, greaterThan(tester.getBottomLeft(find.text('Production')).dy));
    });

    testWidgets('buttons go under each other when they do not fit', (tester) async {
      await show(tester, ActionBar(buttons: [for (final l in ['Redeploy', 'Restart', 'Stop']) AppButton(l, expand: true, onPressed: () => null)]), size: _small, textScale: 2);
      for (final l in ['Redeploy', 'Restart', 'Stop']) {
        expectWhole(tester, l);
      }
      expect(tester.getTopLeft(find.text('Stop')).dx, isNot(greaterThan(200)));
    });

    testWidgets('a lone icon stays beside the row, a badge goes under it', (tester) async {
      await show(
        tester,
        Column(children: [
          AppRow(title: 'Session', subtitle: const Text('Connected'), trailing: AppIconButton(Icons.close, label: 'Close it', onPressed: () {})),
          AppRow(title: 'Server', trailing: StatusBadge.text('Running', Tone.success)),
        ]),
        size: _small,
        textScale: 2,
      );
      expect(tester.getCenter(find.byIcon(Icons.close)).dx, greaterThan(270));
      expect(tester.getTopLeft(find.text('Running')).dy, greaterThanOrEqualTo(tester.getBottomLeft(find.text('Server')).dy));
    });
  });

  testWidgets('a screen reader gets each detail on its own, with its help', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, const EditableSection(title: 'Details', subtitle: 'About this app', fields: [
      FieldSpec('name', 'Name', help: 'What it is called.'),
      FieldSpec('port', 'Port', help: 'Where it listens.'),
    ], values: {'name': 'shop', 'port': '80'}));
    expect(find.semantics.byLabel('Name\nshop'), findsOne);
    expect(find.semantics.byLabel('Port\n80'), findsOne);
    expect(find.semantics.byLabel('About this app'), findsOne);
    for (final (name, help) in [('Name', 'What it is called.'), ('Port', 'Where it listens.')]) {
      final node = find.semantics.byLabel('About $name').evaluate().single;
      expect(node.tooltip, help);
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    }
    tester.semantics.tap(find.semantics.byLabel('About Port'));
    await tester.pumpAndSettle();
    expect(find.text('Where it listens.'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a tap anywhere on the words shows the help', (tester) async {
    await show(tester, const AppRows(children: [DetailRow('Port', '80', help: 'Where it listens.')]));
    expect(tester.getSize(find.byType(Tooltip)).height, greaterThanOrEqualTo(Gap.touch));
    await tester.tap(find.text('80'));
    await tester.pumpAndSettle();
    expect(find.text('Where it listens.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('removing a tag has a full-size area', (tester) async {
    var removed = 0;
    await show(tester, Wrap(children: [AppTag('shop', onRemove: () => removed++)]));
    final size = tester.getSize(find.byType(InkResponse));
    expect(size.width, greaterThanOrEqualTo(Gap.touch));
    expect(size.height, greaterThanOrEqualTo(Gap.touch));
    await tester.tapAt(tester.getTopLeft(find.byType(InkResponse)) + const Offset(3, 3));
    expect(removed, 1);
  });

  testWidgets('buttons and choices work from a keyboard', (tester) async {
    final done = <String>[];
    await show(
      tester,
      Column(children: [
        AppButton('Save', onPressed: () => done.add('save')),
        const AppButton('Off'),
        AppSegmented<int>(options: const [Option(1, 'One'), Option(2, 'Two')], value: 1, onChanged: (v) => done.add('$v')),
      ]),
    );
    Finder ring() => find.byWidgetPredicate((w) => w is Container && w.foregroundDecoration != null || w is AnimatedContainer && w.foregroundDecoration != null);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(find.ancestor(of: find.text('Save'), matching: ring()), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(done, ['save', 'save', '2']);
  });

  testWidgets('on a tablet the title, tabs and buttons line up with the content', (tester) async {
    for (final (narrow, width) in [(true, 720.0), (false, Breaks.maxContent)]) {
      await show(
        tester,
        AppPage(
          title: 'Page',
          narrow: narrow,
          tabs: AppTabs(tabs: const [AppTab('a', 'First')], selected: 'a', onSelect: (_) {}),
          bottomBar: AppButton('Connect', expand: true, onPressed: () => null),
          children: const [SizedBox(key: Key('content'), height: 50, width: double.infinity)],
        ),
        size: const Size(1400, 900),
        bare: true,
      );
      final content = tester.getRect(find.byKey(const Key('content')));
      expect(content.width, width - 24);
      final button = tester.getRect(find.byType(AppButton));
      expect((button.left, button.right), (content.left, content.right));
      expect(tester.getTopLeft(find.text('Page')).dx, closeTo(content.left, 5));
      expect(tester.getTopLeft(find.text('First')).dx, closeTo(content.left, 7));
    }
  });
}
