import 'dart:convert';

import 'package:deckhand/core/api/api_client.dart';
import 'package:deckhand/core/auth/app_lock.dart';
import 'package:deckhand/core/router.dart';
import 'package:deckhand/core/ssh/ssh.dart';
import 'package:deckhand/core/ssh/ssh_commands.dart';
import 'package:deckhand/core/storage/secure_store.dart';
import 'package:deckhand/features/ask/ask_storage.dart';
import 'package:deckhand/features/ask/data/action_log.dart';
import 'package:deckhand/features/ask/data/actions.dart';
import 'package:deckhand/features/ask/data/checks.dart';
import 'package:deckhand/features/ask/data/claude.dart';
import 'package:deckhand/features/ask/data/commands.dart';
import 'package:deckhand/features/ask/data/conversation.dart';
import 'package:deckhand/features/ask/data/settings.dart';
import 'package:deckhand/features/ask/data/subject.dart';
import 'package:deckhand/features/ask/routes.dart';
import 'package:flutter/material.dart';

import '../terminal/support.dart';
import 'pretend_claude.dart';

final shop = 'appstorefront'.padRight(24, '0'), other = 'appcheckout'.padRight(24, '0');

void main() {
  group('commands', () {
    final box = '$shop-081500';
    test('every example on the list passes, and is quoted word by word', () {
      for (final f in commandForms) {
        final c = readCommand(f.example.replaceAll('NAME', box));
        expect(c.changes, f.changes);
        for (final w in c.words) {
          expect(checkedCommand(c.words, seconds: 5), contains(w));
        }
      }
      expect(readCommand('  sudo   docker ps   -a ').text, 'docker ps -a');
    });

    for (final bad in [
      'rm -rf /',
      'docker ps; reboot',
      'docker ps && reboot',
      'docker ps | sh',
      'docker ps\nreboot',
      r'docker logs --tail 10 $(reboot)',
      'docker logs --tail 10 `reboot`',
      'docker logs --tail 10 -f',
      'docker logs --tail 10 --details x',
      'docker logs -f x',
      'docker exec x sh',
      'docker inspect x',
      'docker rm x',
      'docker stop x',
      'docker restart x y',
      'docker restart -t 0 x',
      'docker volume rm x',
      'docker volume prune -f',
      'docker system prune -af',
      'docker container prune -f',
      'docker image prune -af',
      'docker image prune -a -f',
      'docker builder prune -af',
      'docker builder prune -f --filter until=1h',
      'docker -H tcp://x ps',
      'docker ps --no-trunc',
      'docker ps --format {{json .}}',
      'docker top x',
      'docker stats',
      'cat /etc/shadow',
      'env',
      'printenv',
      'ps aux',
      'journalctl -u ssh -n 10 --no-pager',
      'journalctl -u docker -n 100',
      'systemctl status docker',
      'systemctl restart docker',
      'systemctl is-active --now',
      'du -xh --max-depth=1 /etc',
      'du -xh --max-depth=1 /var/../etc',
      'curl https://x.example.com/?a=b',
      'sudo sudo docker ps',
      'sudo -i',
      'DOCKER_HOST=x docker ps',
      'docker\u00a0ps',
      '',
    ]) {
      test(
        'refuses: ${bad.replaceAll('\n', '⏎')}',
        () => expect(() => readCommand(bad), throwsA(isA<CheckException>())),
      );
    }
  });

  group('plans', () {
    late List<String> sent;
    late Object? fail;
    setUp(() {
      sent = [];
      fail = null;
    });
    AskActions make(Set<AskPower> powers) {
      final checks = AskChecks(
        CheckAccess(
          get: (p, {query}) async => switch (p) {
            '/resources' => [
              {'uuid': shop, 'name': 'Shop', 'type': 'application'},
              {'uuid': other, 'name': 'Money', 'type': 'application'},
            ],
            '/servers' => [
              {'uuid': mainServer, 'name': 'Main'},
            ],
            final x when x == '/applications/$shop' => {'limits_memory': '256m'},
            _ => [],
          },
          run: (_, _) async => const SshResult(0, '', ''),
        ),
        leftOut: {other},
      );
      return AskActions(
        ActionAccess(
          post: (p, {query}) async {
            sent.add('POST $p ${query ?? ''}'.trim());
            if (fail != null) throw fail!;
            return null;
          },
          patch: (p, b) async => sent.add('PATCH $p ${jsonEncode(b)}'),
          run: (s, c, t) async {
            sent.add(c);
            return SshResult(0, 'PASSWORD=hunter2plum\n$other-1 is up\nfine', '');
          },
        ),
        checks,
        powers,
      );
    }

    Map<String, Object?> control(String action, [String? uuid]) => {
      'action': action,
      'resource_uuid': uuid ?? shop,
      'reason': 'r',
    };
    Map<String, Object?> run(String c) => {'server_uuid': mainServer, 'command': c, 'reason': 'r'};
    Map<String, Object?> set_(String k, String v) => {'resource_uuid': shop, 'setting': k, 'value': v, 'reason': 'r'};
    final no = throwsA(isA<CheckException>());

    test('nothing is offered or possible while everything is off', () async {
      expect(actionTools({}), isEmpty);
      final a = make({});
      await expectLater(a.plan('control_resource', control('restart')), no);
      await expectLater(a.plan('change_setting', set_('limits_memory', '512m')), no);
      await expectLater(a.plan('run_command', run('docker ps')), no);
      await expectLater(a.plan('run_command', run('docker restart $shop-1')), no);
      expect(sent, isEmpty);
    });

    test('one ability gives no other', () async {
      final a = make({AskPower.look, AskPower.lookAlone});
      expect(jsonEncode(actionTools(a.powers)), isNot(contains('docker restart')));
      await expectLater(a.plan('run_command', run('docker restart $shop-1')), no);
      await expectLater(a.plan('control_resource', control('stop')), no);
    });

    test('a plan does nothing until it is run', () async {
      final p = await make({AskPower.apps}).plan('control_resource', control('stop'));
      expect((p.verb, p.target, p.danger, p.changes), ('Stop', 'Shop', true, true));
      expect(sent, isEmpty);
      await p.run();
      expect(sent.single, startsWith('POST /applications/$shop/stop'));
    });

    test('left out, unknown and made-up things are refused', () async {
      final a = make(AskPower.values.toSet());
      await expectLater(a.plan('control_resource', control('restart', other)), no);
      await expectLater(a.plan('control_resource', control('restart', 'x/../y')), no);
      await expectLater(a.plan('control_resource', control('delete')), no);
      await expectLater(a.plan('run_command', run('docker logs --tail 9 $other-1')), no);
      await expectLater(a.plan('run_command', run('docker restart coolify')), no);
      await expectLater(a.plan('run_command', run('docker restart coolify-db')), no);
      for (final (k, v) in [
        ('limits_memory', '1m'),
        ('limits_memory', '512m; x'),
        ('limits_cpus', '-1'),
        ('health_check_path', '/a b'),
        ('health_check_path', 'http://x'),
        ('health_check_enabled', 'yes'),
        ('start_command', 'sh'),
      ]) {
        await expectLater(a.plan('change_setting', set_(k, v)), no, reason: '$k $v');
      }
      expect(sent, isEmpty);
    });

    test('a setting shows the old value, and an edit is checked as strictly', () async {
      final p = await make({AskPower.settings}).plan('change_setting', set_('limits_memory', '512m'));
      expect((p.before, p.value), ('256m', '512m'));
      await expectLater(p.edit!('1m'), no);
      await (await p.edit!('1g')).run();
      expect(sent.single, 'PATCH /applications/$shop {"limits_memory":"1g"}');
      final h = await make({AskPower.settings}).plan('change_setting', set_('health_check_enabled', 'true'));
      await h.run();
      expect(sent.last, endsWith('{"health_check_enabled":true}'));
    });

    test('what a command prints is cleaned like everything else', () async {
      final p = await make({AskPower.look}).plan('run_command', run('docker ps -a'));
      await expectLater(p.edit!('docker ps; reboot'), no);
      await expectLater(p.edit!('docker restart $shop-1'), no);
      final out = await p.run();
      expect(out, allOf(contains('fine'), isNot(contains('hunter2')), isNot(contains(other))));
    });

    test('a broken connection is not taken for a no', () async {
      final p = await make({AskPower.apps}).plan('control_resource', control('deploy'));
      fail = const ApiException(ApiErrorKind.timeout, 'x');
      await expectLater(p.run(), throwsA(isA<UnsureException>()));
    });
  });

  group('in the chat', () {
    late PretendClaude claude;
    late List<String> sent;
    void chatTest(
      String name,
      Set<AskPower> powers,
      Future<void> Function(Bench b) body, {
      Size size = const Size(390, 844),
      double textScale = 1,
    }) => terminalTest(
      name,
      size: size,
      textScale: textScale,
      (b) async {
        claude = (await b.tester.runAsync(PretendClaude.start))!;
        addTearDown(() => b.tester.runAsync(claude.stop));
        sent = [];
        await b.app.read(secureStoreProvider).write(AskStorage.key, 'sk-ant-api03-pretendpretendpretend');
        b.app.invalidate(askKeyProvider);
        await b.app.read(leftOutProvider.notifier).save({other});
        for (final p in powers) {
          await b.app.read(askPowersProvider.notifier).set(p, true);
        }
        b.gate.asked.clear();
        await b.go(AskPaths.home);
        await body(b);
      },
      overrides: [
        claudeClientProvider.overrideWithValue((key) => ClaudeClient(key, address: claude.url)),
        actionAccessProvider.overrideWithValue(
          ActionAccess(
            post: (p, {query}) async => sent.add('POST $p'),
            patch: (p, b) async => sent.add('PATCH $p $b'),
            run: (s, c, t) async {
              sent.add(c);
              return const SshResult(0, 'all good', '');
            },
          ),
        ),
      ],
    );

    Future<void> until(Bench b, bool Function() done) async {
      for (var i = 0; i < 60 && !done(); i++) {
        await settle(b.tester, rounds: 2);
      }
      await settle(b.tester, rounds: 6);
      expect(done(), isTrue, reason: 'waited too long');
    }

    AskTurn turn(Bench b) => b.app.read(askProvider(AskSubject.all)).last;
    Future<void> say(Bench b, String text) async {
      await b.tester.enterText(find.byType(TextField), text);
      await b.tester.pump();
      await b.tap(find.byTooltip('Send'));
    }

    (String, Json) control(String action, [String? uuid]) =>
        ('control_resource', {'action': action, 'resource_uuid': uuid ?? shop, 'reason': 'It hangs.'});
    (String, Json) command(String c) => ('run_command', {'server_uuid': mainServer, 'command': c, 'reason': 'To see.'});
    String told(int request) => jsonEncode((claude.requests[request]['messages'] as List).last);

    chatTest('with everything off, Claude gets no actions', {}, (b) async {
      claude.answers.addAll([
        uses([control('restart')]),
        says(answer(links: [shop, other])),
      ]);
      await say(b, 'Restart the shop');
      await until(b, () => turn(b).answer != null);
      expect(jsonEncode(claude.requests.first['tools']), isNot(contains('control_resource')));
      expect('${claude.requests.first['system']}', contains('You can only read'));
      expect(sent, isEmpty);
      expect(find.textContaining('Needs your OK'), findsNothing);
      expect(find.text('Only reads'), findsOneWidget);
      // Nothing to open was read yet, and what is left out never shows up.
      expect(turn(b).answer!.links.any((l) => l.route.contains(other)), isFalse);
    });

    chatTest('a change waits for the card and the fingerprint', {AskPower.apps}, (b) async {
      claude.answers.addAll([
        uses([control('restart')]),
        says(answer(links: [shop])),
      ]);
      await say(b, 'Restart the shop');
      await until(b, () => turn(b).waiting);
      expect(find.text('Needs your OK'), findsOneWidget);
      expect(sent, isEmpty);
      b.gate.yes = false;
      await b.tap('Restart');
      expect(sent, isEmpty);
      expect(turn(b).waiting, isTrue);
      b.gate.yes = true;
      await b.tap('Restart');
      await until(b, () => turn(b).answer != null);
      expect(sent, ['POST /applications/$shop/restart']);
      expect(b.gate.asked, hasLength(2));
      expect(told(1), contains('Coolify accepted it'));
      expect(b.app.read(actionLogProvider).value!.single.ok, isTrue);
      expect(turn(b).answer!.links.single.route, Routes.application(shop));
      await b.go(AskPaths.log);
      expect(find.textContaining('Restart: '), findsOneWidget);
      // The chat is still there after looking around.
      await b.go(AskPaths.home);
      expect(find.text('Restart the shop'), findsOneWidget);
      await b.tap(find.byTooltip('New chat'));
      expect(find.text('What do you want to know?'), findsOneWidget);
    });

    chatTest('a no is a no, and stopping counts as one', {AskPower.apps}, (b) async {
      claude.answers.addAll([
        uses([control('stop')]),
        says(answer()),
        uses([control('stop')]),
        says(answer()),
      ]);
      await say(b, 'x');
      await until(b, () => turn(b).waiting);
      await b.tap("Don't");
      await until(b, () => turn(b).answer != null);
      expect(told(1), contains('declined'));
      await say(b, 'y');
      await until(b, () => turn(b).waiting);
      final chat = b.app.read(askProvider(AskSubject.all).notifier), id = turn(b).items.last.id;
      await b.tap(find.byTooltip('Stop'));
      await chat.approve(id);
      await settle(b.tester);
      expect(sent, isEmpty);
      expect((turn(b).items.last as AskProposal).state, ProposalState.declined);
    });

    chatTest('locking the app ends what waits', {AskPower.apps}, (b) async {
      claude.answers.add(uses([control('deploy')]));
      await say(b, 'x');
      await until(b, () => turn(b).waiting);
      b.app.read(appLockProvider.notifier).lock();
      await settle(b.tester);
      expect(turn(b).running, isFalse);
      expect(sent, isEmpty);
    });

    chatTest('no more than three changes for one question', {AskPower.apps}, (b) async {
      claude.answers.addAll([
        uses([for (var i = 0; i < 5; i++) control('restart')]),
        says(answer()),
      ]);
      await say(b, 'x');
      for (var i = 0; i < 3; i++) {
        await until(b, () => turn(b).waiting);
        await b.app.read(askProvider(AskSubject.all).notifier).approve(turn(b).items.last.id);
        await settle(b.tester, rounds: 3);
      }
      await until(b, () => turn(b).answer != null);
      expect(sent, hasLength(3));
      expect(told(1), contains('No actions are left'));
    });

    chatTest('a command can be edited, within the rules', {AskPower.look}, (b) async {
      claude.answers.addAll([
        uses([command('docker ps')]),
        says(answer()),
      ]);
      await say(b, 'x');
      await until(b, () => turn(b).waiting);
      await b.tap('Edit');
      await settle(b.tester);
      await b.tester.enterText(find.byType(EditableText).last, 'docker ps; reboot');
      await b.tap('Use this');
      expect(find.textContaining('Only one plain command'), findsOneWidget);
      await b.tester.enterText(find.byType(EditableText).last, 'docker ps -a');
      await b.tap('Use this');
      await settle(b.tester);
      expect(sent, isEmpty);
      await b.tap('Run it');
      await until(b, () => turn(b).answer != null);
      expect(sent.single, contains("'ps' '-a'".replaceAll("'", r"'\''")));
      expect(told(1), contains('The owner changed it to'));
      // Only looking needs a tap, but no fingerprint.
      expect(b.gate.asked, isEmpty);
    });

    chatTest('looking can run alone, repairing never', {AskPower.lookAlone, AskPower.repair}, (b) async {
      claude.answers.addAll([
        uses([command('uptime'), command('docker image prune -f')]),
        says(answer()),
      ]);
      await say(b, 'x');
      await until(b, () => turn(b).waiting);
      expect(sent, hasLength(1));
      expect((turn(b).items.last as AskProposal).plan.command, 'docker image prune -f');
      await b.tap('Run it');
      await until(b, () => turn(b).answer != null);
      expect(sent, hasLength(2));
      expect(b.gate.asked, hasLength(1));
    });

    chatTest('Claude can ask back', {}, (b) async {
      claude.answers.addAll([
        uses([
          (
            'ask_owner',
            {
              'question': 'Which one do you mean?',
              'options': ['The shop', 'The blog'],
            },
          ),
        ]),
        says(answer()),
      ]);
      await say(b, 'Is it up?');
      await until(b, () => turn(b).waiting);
      await b.tap('The blog');
      await until(b, () => turn(b).answer != null);
      expect(told(1), contains('The owner says: The blog'));
    });

    chatTest('turning something on needs a yes and the fingerprint', {}, (b) async {
      await b.go(AskPaths.controls);
      b.gate.yes = false;
      await b.tap(AskPower.apps.title);
      await b.tap('Turn on');
      expect(b.app.read(askPowersProvider), isEmpty);
      b.gate.yes = true;
      await b.tap("Don't ask before looking");
      await b.tap('Turn on');
      expect(b.app.read(askPowersProvider), {AskPower.look, AskPower.lookAlone});
      await settle(b.tester);
      await b.tap(AskPower.look.title);
      expect(b.app.read(askPowersProvider), isEmpty);
    });

    for (final (size, scale) in [(const Size(320, 700), 2.0), (const Size(1100, 800), 1.0)]) {
      chatTest('fits at ${size.width} wide, text $scale', AskPower.values.toSet(), size: size, textScale: scale, (
        b,
      ) async {
        claude.answers.addAll([
          uses([
            ('list_resources', {}),
            (
              'change_setting',
              {'resource_uuid': shop, 'setting': 'limits_memory', 'value': '512m', 'reason': 'More room.'},
            ),
          ]),
          says(answer(links: [shop], evidence: [('S1', 1)])),
        ]);
        await settle(b.tester);
        b.app.read(askProvider(AskSubject.all).notifier).ask('x');
        await until(b, () => turn(b).waiting);
        b.app.read(askProvider(AskSubject.all).notifier).approve(turn(b).items.last.id);
        await until(b, () => turn(b).answer != null);
        await b.go(AskPaths.controls);
        await b.tap('Commands');
        await settle(b.tester);
        expect(b.tester.takeException(), isNull);
      });
    }
  });
}
