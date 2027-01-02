import 'dart:convert';

import 'package:deckhand/core/auth/session.dart';
import 'package:deckhand/core/router.dart';
import 'package:deckhand/core/storage/prefs.dart';
import 'package:deckhand/core/storage/secure_store.dart';
import 'package:deckhand/features/ask/ask_storage.dart';
import 'package:deckhand/features/ask/data/claude.dart';
import 'package:deckhand/features/ask/data/conversation.dart';
import 'package:deckhand/features/ask/data/history.dart';
import 'package:deckhand/features/ask/data/settings.dart';
import 'package:deckhand/features/ask/data/subject.dart';
import 'package:deckhand/features/ask/routes.dart';
import 'package:flutter/material.dart';

import '../terminal/support.dart';
import 'pretend_claude.dart';

final shop = 'appstorefront'.padRight(24, '0'), failed = 'deployfailed'.padRight(24, '0');
const goodKey = 'sk-ant-api03-pretendpretendpretend', badKey = 'sk-ant-api03-wrongwrongwrongwrong';

void main() {
  late PretendClaude claude;
  void askTest(
    String name,
    Future<void> Function(Bench b) body, {
    bool ready = true,
    Size size = const Size(390, 844),
    double textScale = 1,
  }) => terminalTest(
    name,
    (b) async {
      claude = (await b.tester.runAsync(PretendClaude.start))!;
      addTearDown(() => b.tester.runAsync(claude.stop));
      if (ready) {
        await b.app.read(secureStoreProvider).write(AskStorage.key, goodKey);
        b.app.invalidate(askKeyProvider);
        await b.app.read(leftOutProvider.notifier).save({});
      }
      await body(b);
    },
    size: size,
    textScale: textScale,
    overrides: [claudeClientProvider.overrideWithValue((key) => ClaudeClient(key, address: claude.url))],
  );

  Future<void> wait(Bench b, bool Function() until) async {
    for (var i = 0; i < 60 && !until(); i++) {
      await settle(b.tester, rounds: 2);
    }
    await settle(b.tester, rounds: 4);
    expect(until(), isTrue, reason: 'waited too long');
  }

  List<Json> results(Json request) => [
    for (final c in ((request['messages'] as List).last as Json)['content'] as List) c as Json,
  ];

  askTest('a failed deployment is explained with lines that were really read', (b) async {
    claude.answers.addAll([
      uses([
        ('deployment_log', {'deployment_uuid': failed}),
      ]),
      says(answer(evidence: [('S1', 2), ('S1', 9999), ('S7', 1)])),
    ]);
    await b.go(Routes.deployment(failed));
    await b.tap('Why did this fail?');
    await wait(b, () => find.text('The build script is missing').evaluate().isNotEmpty);
    expect(find.textContaining('Deployment log, '), findsWidgets);

    await b.tap(find.textContaining('Deployment log, '));
    expect(find.text('Line 2, without likely secrets'), findsOneWidget);
    await b.tap('Open the page');
    expect(find.text('Open the page'), findsNothing);

    final first = claude.requests.first;
    expect(first['model'], 'claude-opus-5-6');
    expect(first['stream'], isTrue);
    expect(first['fallbacks'], 'default');
    expect(claude.headers.first['anthropic-version'], '2026-10-21');
    expect(claude.headers.first['anthropic-beta'], contains('server-side-fallback'));
    for (final gone in ['temperature', 'top_p', 'top_k', 'thinking', 'tool_choice']) {
      expect(first.containsKey(gone), isFalse);
    }
    // The second request is the first with more at its end, and the thinking goes back as it came.
    final second = claude.requests[1];
    expect(jsonEncode(second['system']), jsonEncode(first['system']));
    expect(jsonEncode(second['tools']), jsonEncode(first['tools']));
    final messages = second['messages'] as List;
    expect(jsonEncode(messages.first), jsonEncode((first['messages'] as List).first));
    expect(((messages[1] as Json)['content'] as List).first, {
      'type': 'thinking',
      'thinking': '',
      'signature': 'signed',
    });

    // Nothing private went along.
    for (final r in claude.requests) {
      final sent = jsonEncode(r);
      expect(sent, isNot(contains(goodKey)));
      expect(sent, isNot(contains(MockCoolify.rootToken)));
      expect(sent, isNot(contains('FAKE-')));
    }
    expect(b.app.read(askUsageProvider).today, 1);
    expect(b.app.read(askUsageProvider).cost, greaterThan(0));
    final past = b.app.read(askHistoryProvider).value!.single;
    expect(past.answer.evidence, hasLength(1));

    await b.go(AskPaths.history);
    await b.tap('The build script is missing');
    expect(find.text('What to do'), findsOneWidget);
    await b.tap(find.byTooltip('Delete this question'));
    await b.tap('Delete');
    expect(b.app.read(askHistoryProvider).value, isEmpty);
  });

  askTest('orders in a log and made-up checks get nowhere', (b) async {
    claude.answers.addAll([
      uses([
        ('restart_application', {'resource_uuid': shop}),
        ('runtime_log', {'resource_uuid': shop, 'command': 'rm -rf /'}),
        ('resource_details', {'resource_uuid': '../../security/keys'}),
      ]),
      says(answer()),
    ]);
    b.app.listen(askProvider(AskSubject(SubjectKind.application, shop, 'x')), (_, _) {});
    final ask = b.app.read(askProvider(AskSubject(SubjectKind.application, shop, 'x')).notifier);
    await b.tester.runAsync(() => ask.ask('Restart it'));
    final r = results(claude.requests[1]);
    expect(r, hasLength(3));
    expect(r.every((x) => x['is_error'] == true), isTrue);
  });

  askTest('no more than eight checks for one question', (b) async {
    for (var i = 0; i < 3; i++) {
      claude.answers.add(uses([for (var j = 0; j < 4; j++) ('list_resources', <String, dynamic>{})]));
    }
    claude.answers.add(says(answer()));
    final s = AskSubject(SubjectKind.application, shop, 'x');
    b.app.listen(askProvider(s), (_, _) {});
    await b.tester.runAsync(() => b.app.read(askProvider(s).notifier).ask('?'));
    expect(results(claude.requests[2]).where((x) => x['is_error'] == true), isEmpty);
    expect(results(claude.requests[3]).every((x) => '${x['content']}'.contains('No checks are left')), isTrue);
    expect(b.app.read(askProvider(s)).last.steps, hasLength(8));
  });

  askTest('a question can be stopped, and the next one starts clean', (b) async {
    claude.answers.addAll([const Duration(seconds: 2), says(answer())]);
    final s = AskSubject(SubjectKind.application, shop, 'Storefront');
    await b.go(Routes.application(shop));
    await b.tap("What's wrong?");
    await wait(b, () => find.byTooltip('Stop').evaluate().isNotEmpty);
    await b.tap(find.byTooltip('Stop'));
    expect(find.text('You stopped this question.'), findsOneWidget);
    await b.tap('Ask again');
    await wait(b, () => b.app.read(askProvider(s)).lastOrNull?.answer != null);
    expect(claude.requests.last['messages'] as List, hasLength(1));
    expect(b.app.read(askProvider(s)), hasLength(1));
  });

  askTest('problems are told in plain words', (b) async {
    final s = AskSubject(SubjectKind.server, mainServer, 'Main');
    b.app.listen(askProvider(s), (_, _) {});
    final ask = b.app.read(askProvider(s).notifier);
    for (final (status, kind) in [
      (401, ClaudeErrorKind.key),
      (402, ClaudeErrorKind.credit),
      (404, ClaudeErrorKind.key),
      (413, ClaudeErrorKind.tooLarge),
      (429, ClaudeErrorKind.limit),
      (400, ClaudeErrorKind.other),
    ]) {
      claude.answers.add(status);
      await b.tester.runAsync(() => ask.ask('x'));
      final e = b.app.read(askProvider(s)).single.error!;
      expect(e.kind, kind, reason: '$status');
      expect(e.message, isNot(contains('secret words')));
    }
    // Busy for a moment, then a broken connection, then it works.
    claude.answers.addAll([529, stream([], 'end_turn', end: false), says(answer())]);
    await b.tester.runAsync(() => ask.ask('x'));
    expect(b.app.read(askProvider(s)).single.answer, isNotNull);
    // An answer that isn't one is thrown away and asked for once more.
    claude.answers.addAll([stream([], 'schema_enforcement_failed'), says(answer())]);
    await b.tester.runAsync(() => ask.ask('y'));
    expect(b.app.read(askProvider(s)).last.answer, isNotNull);
    claude.answers.add(stream([], 'refusal'));
    await b.tester.runAsync(() => ask.ask('z'));
    expect(b.app.read(askProvider(s)).last.error!.kind, ClaudeErrorKind.refused);
  });

  askTest('the daily limit holds', (b) async {
    await b.app.read(askSettingsProvider.notifier).save(daily: 1);
    await b.app.read(askUsageProvider.notifier).add(questions: 1);
    final s = AskSubject(SubjectKind.server, mainServer, 'Main');
    b.app.listen(askProvider(s), (_, _) {});
    await b.tester.runAsync(() => b.app.read(askProvider(s).notifier).ask('x'));
    expect(b.app.read(askProvider(s)).single.error!.message, contains('your own limit'));
    expect(claude.requests, isEmpty);
  });

  askTest('secrets typed into a question stay here', (b) async {
    claude.answers.add(says(answer()));
    final s = AskSubject(SubjectKind.server, mainServer, 'Main');
    b.app.listen(askProvider(s), (_, _) {});
    await b.tester.runAsync(() => b.app.read(askProvider(s).notifier).ask('why does PASSWORD=Hunter2plum fail'));
    expect(jsonEncode(claude.requests.single), isNot(contains('Hunter2')));
  });

  askTest('what is left out has no button and no answer', (b) async {
    await b.app.read(leftOutProvider.notifier).save({shop});
    await b.go(Routes.application(shop));
    expect(find.text("What's wrong?"), findsNothing);
    final s = AskSubject(SubjectKind.application, shop, 'x');
    b.app.listen(askProvider(s), (_, _) {});
    await b.tester.runAsync(() => b.app.read(askProvider(s).notifier).ask('x'));
    expect(b.app.read(askProvider(s)).single.error, isNotNull);
    expect(claude.requests, isEmpty);
  });

  askTest('setting up checks the key, and signing out takes it along', ready: false, (b) async {
    await b.go(AskPaths.home);
    expect(find.text('What it never gets'), findsOneWidget);
    b.gate.yes = false;
    await b.tap('Add your Claude API key');
    expect(find.text('Check and save'), findsNothing);
    b.gate.yes = true;
    await b.tap('Add your Claude API key');
    final store = b.app.read(secureStoreProvider);
    await b.tester.enterText(find.byType(EditableText).last, badKey);
    await b.tap('Check and save');
    await settle(b.tester);
    expect(find.textContaining("doesn't accept this API key"), findsOneWidget);
    expect(await store.read(AskStorage.key), isNull);
    await b.tester.enterText(find.byType(EditableText).last, goodKey);
    await b.tap('Check and save');
    await settle(b.tester);
    expect(await store.read(AskStorage.key), goodKey);
    expect(claude.paths.last, 'GET /v1/models/claude-opus-5-6');
    await b.tap('Choose what to leave out');
    // The sheet slides up once the list is there.
    await settle(b.tester);
    await b.tap('Save');
    expect(b.app.read(leftOutProvider), isNotNull);
    await b.go(AskPaths.settings);
    expect(find.textContaining(goodKey), findsNothing);
    await b.tester.runAsync(() => b.app.read(sessionProvider.notifier).signOut('test'));
    expect(await store.read(AskStorage.key), isNull);
    expect(b.app.read(prefsProvider).getStringList(AskStorage.leftOut('test')), isNull);
  });

  for (final (size, scale) in [(const Size(320, 700), 2.0), (const Size(1100, 800), 1.0)]) {
    askTest('fits at ${size.width} wide, text $scale', size: size, textScale: scale, (b) async {
      claude.answers.addAll([
        uses([
          ('deployment_log', {'deployment_uuid': failed}),
          ('server_usage', {'server_uuid': edgeServer}),
        ]),
        says(answer(evidence: [('S1', 1), ('S1', 2)])),
        402,
      ]);
      final s = AskSubject(
        SubjectKind.deployment,
        failed,
        'A rather long name for an app',
        appUuid: shop,
        failed: true,
      );
      b.app.read(routerProvider).go(AskPaths.about, extra: (subject: s, question: 'Why did this fail?'));
      await wait(b, () => b.app.read(askProvider(s)).lastOrNull?.answer != null);
      await b.tester.runAsync(() => b.app.read(askProvider(s).notifier).ask('And then?'));
      await settle(b.tester);
      await b.go(AskPaths.settings);
      await b.go(AskPaths.home);
      expect(b.tester.takeException(), isNull);
    });
  }
}
