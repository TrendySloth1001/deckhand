import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  test('a line loses what is said twice and keeps the rest', () {
    (String, LogLevel?) read(String s) => (LogText.parse(s).text, LogText.parse(s).level);
    expect(read('2027-01-01T14:32:34.431Z ERROR Could not send'), ('Could not send', LogLevel.error));
    expect(read('[2027-01-01 14:32:34,123] WARN: slow'), ('slow', LogLevel.warning));
    expect(read('\x1B[32minfo\x1B[0m ready'), ('info ready', null));
    expect(read('[error] it broke'), ('it broke', LogLevel.error));
    expect(read('No errors found'), ('No errors found', null));
    expect(read('ERRORS: 0'), ('ERRORS: 0', null));
    expect(read('{not json}'), ('{not json}', null));
    expect(read(''), ('', null));
    expect(LogText.parse('    at run (app.js:1)').starts, false);
  });

  test('JSON from the usual loggers reads as a sentence', () {
    final l = LogText.parse(
      '{"level":50,"time":1,"pid":1,"req":{"method":"GET","url":"/a"},"res":{"statusCode":500},"responseTime":12.4,"msg":"request failed","err":{"message":"boom"}}',
    );
    expect(l.text, 'GET /a 500 · request failed · boom · 12 ms');
    expect(l.level, LogLevel.error);
    expect(LogText.parse('{"level":"warn","a":1}').text, 'a: 1');
  });

  testWidgets('only errors, a tap for everything, and two fingers for the size', (tester) async {
    var size = 12.0;
    await show(
      tester,
      StatefulBuilder(
        builder: (context, set) => LogView(
          lines: [LogLine('{"level":"error","msg":"boom","order":7}', time: '10:00:00'), LogLine('INFO fine')],
          least: LogLevel.error,
          textSize: size,
          onTextSize: (s) => set(() => size = s),
        ),
      ),
    );
    expect(find.textContaining('fine'), findsNothing);
    final a = await tester.startGesture(const Offset(100, 300)), b = await tester.startGesture(const Offset(200, 300));
    await b.moveTo(const Offset(250, 300));
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(size, closeTo(18, 0.1));
    await tester.tap(find.textContaining('boom'));
    await tester.pumpAndSettle();
    expect(find.textContaining('"order": 7'), findsOneWidget);
  });

  testWidgets('the full view turns the screen and ends with its page', (tester) async {
    final turned = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'SystemChrome.setPreferredOrientations') turned.add(c.arguments);
      return null;
    });
    await show(tester, const AppPage(title: 'Logs here', body: Center(child: FullViewButton())));
    await tester.tap(find.byType(FullViewButton));
    await tester.pumpAndSettle();
    expect(find.text('Logs here'), findsNothing);
    expect(turned.single, hasLength(2));
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(fullView.value, false);
    expect(turned.last, isEmpty);
  });
}
