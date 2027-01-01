import 'package:deckhand/core/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../mock/client.dart';
import '../../support/app.dart';
import 'support.dart';

/// openApp fails on any overflow, so drawing each screen is the test.
void main() {
  for (final (name, size, scale, brightness) in [
    ('a small phone with large text', const Size(320, 640), 2.0, Brightness.light),
    ('a dark phone', const Size(390, 844), 1.0, Brightness.dark),
    ('a tablet', const Size(1200, 900), 1.0, Brightness.light),
  ]) {
    appTest('every screen fits $name', (tester) async {
      final mock = await startMock(tester);
      await tester.runAsync(() async {
        final c = Client(mock);
        await c.patch('/services/$queue', {'name': 'a-very-long-service-name-' * 5, 'description': 'long words ' * 20});
        await c.patch('/services/$queue/applications/${id('subqueueworker')}', {
          'human_name': 'AVeryLongNameWithoutAnySpacesInIt' * 3,
          'image': 'registry.example.com/${'deep/' * 15}worker:1.4',
          'url': 'https://${'long-' * 10}name.example.com',
        });
      });
      final container = await open(
        tester,
        mock,
        Routes.service(queue),
        size: size,
        textScale: scale,
        brightness: brightness,
      );
      Future<void> look() async {
        final list = find.byType(ListView);
        for (var i = 0; i < 6 && list.evaluate().isNotEmpty; i++) {
          await tester.drag(list.first, const Offset(0, -500));
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(tester.takeException(), isNull);
      }

      await look();
      for (final location in [
        for (final t in ['logs', 'compose', 'settings', 'environment', 'storage', 'tasks', 'containers', 'manage'])
          Routes.service(queue, tab: t),
        '/services/$queue/applications/${id('subqueueworker')}',
        '/services/$queue/applications/${id('subqueueworker')}?tab=logs',
        '/services/$queue/databases/${id('subqueuemariadb')}',
        '/services/$queue/databases/${id('subqueuemariadb')}?tab=restore',
      ]) {
        container.read(routerProvider).go(location);
        await settle(tester, rounds: 5);
        await look();
      }
    });
  }
}
