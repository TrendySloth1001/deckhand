import 'dart:convert';

import 'package:deckhand/core/router.dart';
import 'package:deckhand/features/services/widgets/header.dart';
import 'package:deckhand/features/services/widgets/secret_code.dart';
import 'package:deckhand/features/shared_resource/shared_resource.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/mock/mock_coolify.dart';
import '../../support/app.dart';
import 'support.dart';

void main() {
  appTest('every tab opens, and a part can be opened from the overview', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.service(wiki));
    expect(find.text('team-wiki'), findsWidgets);
    expect(find.text('postgresql'), findsOneWidget);
    expect(find.text('wiki.example.com'), findsOneWidget);
    for (final (label, type) in [
      ('Logs', RuntimeLogsView),
      ('Environment', EnvVarsSection),
      ('Compose', SecretCode),
      ('Settings', EditableSection),
      ('Storage', StoragesSection),
      ('Tasks', ScheduledTasksSection),
      ('Containers', ContainersSection),
      ('Manage', DangerSection),
    ]) {
      final tab = find.descendant(of: find.byType(AppTabs), matching: find.text(label));
      await tester.ensureVisible(tab);
      await tester.pump();
      await tester.tap(tab);
      await settle(tester, rounds: 5);
      expect(find.byType(type, skipOffstage: false), findsWidgets, reason: label);
    }
    final first = find.descendant(of: find.byType(AppTabs), matching: find.text('Overview'));
    await tester.ensureVisible(first);
    await tester.pump();
    await tester.tap(first);
    await settle(tester, rounds: 3);
    await pressText(tester, 'postgresql');
    expect(find.text('Public access'), findsOneWidget);
  });

  appTest('says which part is down in a degraded service, and the logs tab chooses a part', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.service(queue));
    expect(find.widgetWithText(SummaryCard, 'Degraded'), findsOneWidget);
    expect(find.text('1 part needs attention'), findsOneWidget);
    expect(find.text('worker: stopped'), findsOneWidget);
    await press(tester, 'Open worker');
    expect(find.text('Name in the compose file'), findsOneWidget);

    await open(tester, mock, Routes.service(queue, tab: 'logs'));
    RuntimeLogsView view() => tester.widget(find.byType(RuntimeLogsView));
    expect(view().subPath, 'applications/${id('subqueuedashboard')}');
    await tester.tap(find.text('Dashboard'));
    await settle(tester, rounds: 4);
    await pressText(tester, 'mariadb');
    expect(view().subPath, 'databases/${id('subqueuemariadb')}');
  });

  appTest('stops, starts, and pulls and restarts', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.service(wiki));
    await press(tester, 'Stop');
    expect(find.text('Clean up Docker'), findsOneWidget);
    await press(tester, 'Stop');
    await settle(tester, rounds: 30);
    expect((await read(tester, mock, '/services/$wiki'))['status'], startsWith('exited'));

    await open(tester, mock, Routes.service(wiki));
    expect(find.text('Stopped'), findsWidgets);
    await press(tester, 'Start');
    await settle(tester, rounds: 30);
    expect((await read(tester, mock, '/services/$wiki'))['status'], startsWith('running'));

    await tester.tap(find.byTooltip('More actions'));
    await settle(tester, rounds: 4);
    await pressText(tester, 'Pull latest images and restart');
    await press(tester, 'Restart');
    expect(find.text('Restarting'), findsWidgets);
  });

  appTest('settings are rows first, and an edit is saved', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.service(wiki, tab: 'settings'));
    expect(find.byType(TextField), findsNothing);
    await edit(tester, 'Service details');
    await fill(tester, 'Name *', 'ab');
    await press(tester, 'Save');
    expect(find.text('Use at least 3 characters.'), findsOneWidget);
    await fill(tester, 'Name *', 'handbook');
    await press(tester, 'Save');
    expect(find.text('handbook'), findsWidgets);
    expect((await read(tester, mock, '/services/$wiki'))['name'], 'handbook');
  });

  appTest('the compose file is read-only until Edit, and a bad file is refused', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.service(wiki, tab: 'compose'));
    expect(find.byType(TextField), findsNothing);
    await pressText(tester, 'Generated');
    expect(find.text('What Coolify runs, made from the source.'), findsOneWidget);
    await edit(tester, 'Compose file');
    await fill(tester, 'Compose file *', 'nothing: here\n');
    await press(tester, 'Save');
    expect(find.textContaining('must contain a "services" section'), findsWidgets);
    const file = "services:\n  solo:\n    image: 'registry.example.com/sólo:1'\n";
    await fill(tester, 'Compose file *', file);
    await press(tester, 'Save');
    expect((await read(tester, mock, '/services/$wiki'))['docker_compose_raw'], file);
    expect(utf8.encode(file).length, greaterThan(file.length));
  });

  appTest('the compose file is shown and edited only after the phone confirms', (tester) async {
    final mock = await startMock(tester);
    final lock = watchLock(await open(tester, mock, Routes.service(wiki, tab: 'compose')))..allow = false;
    expect(find.byType(CodeView), findsNothing);
    await press(tester, 'Show');
    await edit(tester, 'Compose file');
    expect(lock.asked, 2);
    expect(find.byType(CodeView), findsNothing);
    expect(find.byType(TextField), findsNothing);
    lock.allow = true;
    await press(tester, 'Show');
    expect(find.byType(CodeView), findsOneWidget);
    await press(tester, 'Hide');
    expect(find.byType(CodeView), findsNothing);
  });

  appTest('the header says where it is, and only Restart and Stop are pinned', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.service(wiki));
    final header = find.byType(ServiceStatusLine);
    expect(find.descendant(of: header, matching: find.textContaining(' / ')), findsOneWidget);
    final bar = tester.widget<ActionBar>(find.byType(ActionBar));
    expect(
      [for (final b in bar.buttons) (b.label, b.icon, b.kind)],
      [('Restart', null, ButtonKind.normal), ('Stop', null, ButtonKind.danger)],
    );
    expect(find.descendant(of: find.byType(AppBar), matching: find.byTooltip('More actions')), findsOneWidget);
    await tester.tap(find.byTooltip('More actions'));
    await settle(tester, rounds: 4);
    expect(find.text('Open in the browser'), findsOneWidget);
  });

  appTest('a token without secrets gets an explanation, and a missing service an error', (tester) async {
    final mock = await startMock(tester);
    await open(tester, mock, Routes.service(wiki, tab: 'compose'), token: MockCoolify.readToken);
    expect(find.text('Hidden from this token'), findsOneWidget);
    expect(find.widgetWithText(AppButton, 'Edit'), findsNothing);
    await press(tester, 'Restart');
    await press(tester, 'Restart');
    expect(find.textContaining('ermission'), findsWidgets);
    expect((await read(tester, mock, '/services/$wiki'))['status'], startsWith('running'));

    await open(tester, mock, Routes.service('missing'));
    expect(find.text('Not found'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });
}
