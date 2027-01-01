import 'package:deckhand/core/auth/session.dart';
import 'package:deckhand/core/router.dart';
import 'package:deckhand/core/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../tool/mock/mock_coolify.dart';
import 'support/app.dart';

void main() {
  test('addresses are cleaned up, and http is refused outside debug', () {
    expect(normaliseAddress('coolify.example.com'), 'https://coolify.example.com');
    expect(normaliseAddress(' https://coolify.example.com/projects?x=1 '), 'https://coolify.example.com');
    expect(normaliseAddress('https://coolify.example.com:8443/'), 'https://coolify.example.com:8443');
    expect(() => normaliseAddress('http://coolify.example.com', allowHttp: false), throwsFormatException);
    expect(() => normaliseAddress('https://user:pass@coolify.example.com'), throwsFormatException);
    expect(() => normaliseAddress(''), throwsFormatException);
  });

  test('a connection never prints its token', () {
    expect(const Connection(id: 'a', name: 'n', baseUrl: 'https://x.example.com', token: 'topsecret').toString(), isNot(contains('topsecret')));
  });

  test('every theme can be read', () {
    for (final a in accents) {
      for (final b in Brightness.values) {
        for (final s in SurfaceStyle.values) {
          final c = AppColors.from(accent: a.color, brightness: b, surface: s);
          final name = '${a.name} ${b.name} ${s.name}';
          for (final on in [c.app, c.card, c.well, c.raised]) {
            for (final (what, fg) in [('fg', c.fg), ('dim', c.fgDim), ('faint', c.fgFaint), ('accent', c.accentText), ('success', c.success), ('warning', c.warning), ('error', c.error)]) {
              expect(contrast(fg, on), greaterThanOrEqualTo(4.3), reason: '$name $what');
            }
          }
          expect(contrast(c.onAccent, c.accent), greaterThanOrEqualTo(3.1), reason: '$name button');
        }
      }
    }
  });

  testWidgets('the app opens signed in, on a phone and a tablet', (tester) async {
    final mock = (await tester.runAsync(() => MockCoolify.start(speed: 50)))!;
    addTearDown(() => tester.runAsync(mock.stop));
    await openApp(tester, mock, Routes.servers);
    expect(find.text('Servers'), findsWidgets);
    tester.view.physicalSize = const Size(1200, 900);
    await settle(tester, rounds: 2);
    expect(find.text('Test Coolify'), findsOneWidget);
  });
}
