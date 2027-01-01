import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

/// Draws every screen of this section. An overflow fails the test.
void main() {
  const tabs = ['overview', 'deployments', 'settings', 'previews', 'servers', 'dns', 'security'];
  const pages = [
    ('applong', ['general', 'domains', 'build', 'source', 'container', 'health', 'limits', 'advanced']),
    ('appreports', ['domains', 'build', 'webhooks', 'swarm']),
    ('appimporter', ['build']),
  ];
  final screens = [
    for (final app in ['applong', 'appstorefront', 'appcheckout'])
      for (final tab in tabs) appPath(app, tab: tab),
    for (final (app, sections) in pages)
      for (final s in sections) settingsPath(app, s),
    '/applications/${uid('appstorefront')}/previews/41',
  ];

  for (final (name, size, scale, brightness) in const [
    ('a small phone with very large text', Size(320, 640), 2.0, Brightness.light),
    ('a dark phone', Size(390, 844), 1.0, Brightness.dark),
    ('a tablet', Size(1200, 900), 1.0, Brightness.light),
  ]) {
    appTest('every screen fits on $name', screens.first, (tester, t) async {
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      for (final screen in screens) {
        t.container.read(routerProvider).go(screen);
        await settle(tester, rounds: 6);
        expect(tester.takeException(), isNull, reason: screen);
        // Long pages are built as they scroll into view.
        for (var i = 0; i < 12; i++) {
          final list = find.byType(ListView);
          if (list.evaluate().isEmpty) break;
          await tester.drag(list.first, Offset(0, -size.height * 0.7), warnIfMissed: false);
          await tester.pump(const Duration(milliseconds: 40));
          expect(tester.takeException(), isNull, reason: '$screen, scrolled');
        }
      }
    });
  }
}
