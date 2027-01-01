import 'package:deckhand/core/auth/app_lock.dart';
import 'package:deckhand/core/router.dart';
import 'package:deckhand/core/ssh/ssh.dart';
import 'package:deckhand/features/terminal/data/terminals.dart';
import 'package:deckhand/features/terminal/paths.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart' as t;
import 'package:xterm/xterm.dart';

import 'support.dart';

void main() {
  String screen(Bench b) => b.app.read(terminalsProvider).last.terminal.buffer.getText();

  terminalTest('goes from the list to a container', (b) async {
    await b.setUp(mainServer);
    await b.go(Routes.terminal);
    expect(find.text('No open sessions'), findsOneWidget);
    await b.tap('New session');
    expect(find.text('root@server.example.com'), findsOneWidget);
    expect(find.text("Coolify can't reach it"), findsOneWidget);
    await b.tap('apps-main');
    expect(find.text('storefront-abc'), findsOneWidget);
    expect(find.textContaining('evil'), findsNothing);
    await b.tap('storefront-abc');
    final shell = b.ssh.shells.single;
    expect(shell.command, allOf(contains('docker exec -it'), contains('storefront-abc'), contains('exec bash')));
    shell.say('hello from the container\r\n');
    await b.tester.pump();
    expect(screen(b), contains('hello from the container'));
    // Back leads to the sessions, not to the choice of a container.
    await b.tap(find.byTooltip('Back'));
    expect(find.text('1 session'), findsOneWidget);
    expect(find.text('hello from the container'), findsOneWidget);
  });

  terminalTest('asks for the fingerprint first, and opens nothing without it', (b) async {
    await b.setUp(mainServer);
    b.gate
      ..yes = false
      ..asked.clear();
    await b.go(Routes.shell(mainServer));
    expect(b.gate.asked, ['Open a terminal on apps-main']);
    expect(b.ssh.shells, isEmpty);
    await b.tap('Open terminal');
    expect(b.ssh.shells, isEmpty);
    b.gate.yes = true;
    await b.tap('Open terminal');
    expect(b.ssh.shells, hasLength(1));
  });

  terminalTest('the console of an app opens its only container, and lists several', (b) async {
    String line(String name) => '{"Names":"$name","Image":"postgres:16","Status":"Up"}\n';
    final other = line('someone-else');
    b.ssh.answers['docker ps'] = SshResult(0, '${line('web-abc123-1')}$other', '');
    await b.setUp(mainServer);
    await b.go(Routes.console(mainServer, of: 'abc123', name: 'shop'));
    expect(find.text('web-abc123-1'), findsWidgets);
    expect(find.text('Open a console in'), findsNothing);
    b.ssh.answers['docker ps'] = SshResult(0, '${line('web-abc123-1')}${line('worker-abc123-1')}$other', '');
    await b.go(Routes.home);
    await b.go(Routes.console(mainServer, of: 'abc123', name: 'shop'));
    expect(find.text('Open a console in'), findsOneWidget);
    expect(find.text('worker-abc123-1'), findsOneWidget);
    expect(find.text('someone-else'), findsNothing);
  });

  terminalTest('the console of an app starts with setting SSH up', (b) async {
    await b.go(Routes.console(mainServer, of: 'abc123', name: 'shop'));
    expect(find.text('Open a console in'), findsNothing);
    expect(find.textContaining('SSH'), findsWidgets);
  });

  terminalTest('a hostile container name is refused', (b) async {
    await b.setUp(mainServer);
    await b.go(Routes.shell(mainServer, container: r"x'; $(reboot) #"));
    expect(find.text("This container's name isn't valid."), findsOneWidget);
    expect(b.ssh.shells, isEmpty);
    expect(b.ssh.commands.join(), isNot(contains('reboot')));
  });

  terminalTest('types with the extra keys, and fits the screen', (b) async {
    await b.setUp(mainServer);
    await b.go(Routes.shell(mainServer));
    final shell = b.ssh.shells.single;
    final term = b.app.read(terminalsProvider).single.terminal;
    expect((shell.columns, shell.rows), (term.viewWidth, term.viewHeight));
    expect(shell.columns, lessThan(80));
    final rows = shell.rows;
    await b.tap(find.bySemanticsLabel('Ctrl'));
    term.textInput('c');
    term.textInput('c');
    await b.tap(find.bySemanticsLabel('Tab'));
    await b.tap(find.bySemanticsLabel('Up'));
    await b.tap(find.bySemanticsLabel('Pipe'));
    expect(shell.typed.toString(), '\x03c\t\x1b[A|');
    // The keyboard takes half of the screen.
    b.tester.view.viewInsets = const FakeViewPadding(bottom: 400);
    await settle(b.tester, rounds: 2);
    expect(shell.rows, lessThan(rows));
    expect(b.tester.getBottomLeft(find.bySemanticsLabel('Esc')).dy, lessThanOrEqualTo(844 - 400));
  });

  terminalTest('asks before pasting lines that run', (b) async {
    await b.setUp(mainServer);
    await b.go(Routes.shell(mainServer));
    final shell = b.ssh.shells.single;
    b.clipboard = 'ls -la';
    await b.tap(find.byTooltip('Paste'));
    expect(shell.typed.toString(), 'ls -la');
    shell.typed.clear();
    b.clipboard = 'one\ntwo\n';
    await b.tap(find.byTooltip('Paste'));
    expect(find.text('Paste 2 lines?'), findsOneWidget);
    await b.tap('Cancel');
    expect(shell.typed.toString(), isEmpty);
    await b.tap(find.byTooltip('Paste'));
    await b.tap(find.text('Paste'));
    expect(shell.typed.toString(), 'one\rtwo\r');
    shell.typed.clear();
    // A keyboard that pastes by itself is asked about too.
    b.app.read(terminalsProvider).single.terminal.textInput('a\nb');
    await settle(b.tester, rounds: 3);
    expect(find.text('Paste 2 lines?'), findsOneWidget);
    expect(shell.typed.toString(), isEmpty);
  });

  terminalTest('copies what is selected', (b) async {
    await b.setUp(mainServer);
    await b.go(Routes.shell(mainServer));
    b.ssh.shells.single.say('copy me please');
    await b.tester.pump();
    expect(find.byTooltip('Copy'), findsNothing);
    final s = b.app.read(terminalsProvider).single;
    s.controller.setSelection(s.terminal.buffer.createAnchor(0, 0), s.terminal.buffer.createAnchor(7, 0));
    await b.tester.pump();
    await b.tap(find.byTooltip('Copy'));
    expect(b.clipboard, 'copy me');
  });

  terminalTest('says why it ended, and connects again', (b) async {
    await b.setUp(mainServer);
    await b.go(Routes.shell(mainServer));
    b.ssh.connections.last.close();
    await settle(b.tester, rounds: 3);
    expect(find.text('The connection was closed.'), findsOneWidget);
    await b.tap('Reconnect');
    expect(b.ssh.shells, hasLength(2));
    b.ssh.hostKey = otherKey;
    b.ssh.connections.last.close();
    await settle(b.tester, rounds: 3);
    await b.tap('Reconnect');
    expect(find.textContaining('key has changed'), findsOneWidget);
    expect(find.text('Reconnect'), findsNothing);
    await b.tap('SSH settings');
    expect(find.text('Server key'), findsOneWidget);
  });

  terminalTest('a container without a shell says so', (b) async {
    await b.setUp(mainServer);
    await b.go(Routes.shell(mainServer, container: 'tiny'));
    b.ssh.shells.single.end(127);
    await settle(b.tester, rounds: 3);
    expect(find.text('This container has no shell to open.'), findsOneWidget);
  });

  terminalTest('locking closes every session', (b) async {
    await b.setUp(mainServer);
    await b.go(Routes.shell(mainServer));
    b.gate.yes = false;
    b.app.read(appLockProvider.notifier).lock();
    await settle(b.tester, rounds: 3);
    expect(b.app.read(terminalsProvider), isEmpty);
    expect(b.ssh.shells.single.closed, isTrue);
    b.gate.yes = true;
    await b.tap('Unlock');
    expect(find.text('No terminal is open here'), findsOneWidget);
    expect(b.ssh.shells, hasLength(1));
    await b.tap('Open terminal');
    expect(b.ssh.shells, hasLength(2));
  });

  terminalTest('keeps several sessions, on one connection', (b) async {
    await b.setUp(mainServer);
    await b.go(Routes.shell(mainServer));
    await b.tap(find.byTooltip('More'));
    await b.tap('New session');
    expect(b.ssh.shells, hasLength(2));
    expect(b.ssh.open, 1);
    await b.tap(find.byTooltip('More'));
    await b.tap('Switch session');
    await b.tap('1. apps-main');
    expect(
      b.tester.widget<TerminalView>(find.byType(TerminalView)).terminal,
      b.app.read(terminalsProvider).first.terminal,
    );
    await b.go(Routes.terminal);
    expect(find.text('2 sessions'), findsOneWidget);
    expect(find.text('apps-main (2)'), findsOneWidget);
    expect(b.ssh.shells.where((s) => s.closed), isEmpty);
    await b.tap(find.byTooltip('Options for apps-main (2)'));
    await b.tap('Close session');
    expect(b.ssh.shells.where((s) => s.closed), isEmpty);
    await b.tap('Close session');
    expect(find.text('1 session'), findsOneWidget);
    expect(b.ssh.shells.map((s) => s.closed), [false, true]);
    await b.tap(find.byTooltip('Options for apps-main'));
    await b.tap('New session here');
    expect(b.ssh.shells, hasLength(3));
    await b.tap(find.byTooltip('Back'));
    await settle(b.tester);
    await b.tap(find.byTooltip('Close all'));
    await b.tap('Close all');
    expect(find.text('No open sessions'), findsOneWidget);
    expect(b.ssh.shells.every((s) => s.closed), isTrue);
    await b.tester.pump(const Duration(seconds: 11));
    expect(b.ssh.open, 0);
  });

  terminalTest('a session can have a name of its own', (b) async {
    await b.setUp(mainServer);
    await b.go(Routes.shell(mainServer));
    await b.go(Routes.terminal);
    await b.tap(find.byTooltip('Options for apps-main'));
    await b.tap('Rename');
    await b.tester.enterText(find.byType(TextField).last, ' backups ');
    await b.tap('Save');
    expect(find.text('backups'), findsOneWidget);
    expect(find.textContaining('Connected · apps-main'), findsOneWidget);
    await b.tap('backups');
    expect(find.byType(TerminalView), t.findsOneWidget);
    expect(b.ssh.shells, hasLength(1));
  });

  terminalTest('changes the text size and remembers it', (b) async {
    await b.setUp(mainServer);
    await b.go(Routes.shell(mainServer));
    final columns = b.ssh.shells.single.columns;
    await b.tap(find.byTooltip('More'));
    await b.tap('Text size');
    await b.tap('20');
    expect(b.ssh.shells.single.columns, lessThan(columns));
    expect(b.app.read(terminalTextSizeProvider), 20);
  });

  terminalTest('shows an error with a way to try again', (b) async {
    await b.setUp(mainServer);
    b.ssh.answers['docker ps'] = const SshResult(1, '', 'denied');
    await b.go(TerminalPaths.targets(mainServer));
    expect(find.textContaining("Docker didn't answer"), findsOneWidget);
    b.ssh.answers['docker ps'] = const SshResult(0, containersOutput, '');
    await b.tap('Try again');
    expect(find.text('postgres-def'), findsOneWidget);
    await b.go(Routes.shell('nosuchserver'));
    expect(find.text('Not found'), findsOneWidget);
  });

  group('draws without overflow', () {
    for (final (name, size, scale, brightness) in [
      ('small with large text', const Size(320, 640), 2.0, Brightness.light),
      ('dark phone', const Size(390, 844), 1.0, Brightness.dark),
      ('tablet', const Size(1200, 900), 1.0, Brightness.light),
    ]) {
      terminalTest(
        name,
        (b) async {
          final long = 'a-very-long-container-name-${'x' * 120}';
          b.ssh.answers['docker ps'] = SshResult(
            0,
            '$containersOutput{"Names":"$long","Image":"registry.example.com/$long","Status":"Up"}',
            '',
          );
          await b.go(Routes.terminal);
          await b.go(TerminalPaths.setup(edgeServer));
          await b.tap('Connect');
          expect(find.text('Is this your server?'), findsOneWidget);
          await b.tap('Cancel');
          await b.setUp(mainServer);
          await b.go(TerminalPaths.setup(mainServer));
          await b.tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
          await settle(b.tester, rounds: 3);
          b.ssh.hostKey = otherKey;
          await b.tap('Test');
          await b.tester.drag(find.byType(Scrollable).first, const Offset(0, 5000));
          await settle(b.tester, rounds: 3);
          await b.tap('Review the new key');
          await b.tap('Cancel');
          b.ssh.hostKey = firstKey;
          await b.go(TerminalPaths.targets(mainServer));
          await b.go(Routes.shell(mainServer, container: long));
          expect(find.byType(TerminalView), t.findsOneWidget);
          b.tester.view.viewInsets = FakeViewPadding(bottom: size.height * 0.45);
          await settle(b.tester, rounds: 3);
          b.ssh.connections.last.close();
          await settle(b.tester, rounds: 3);
          b.tester.view.viewInsets = FakeViewPadding.zero;
          await b.go(Routes.terminal);
          expect(find.text('1 session'), findsOneWidget);
        },
        size: size,
        textScale: scale,
        brightness: brightness,
      );
    }
  });
}
