import 'package:deckhand/core/auth/session.dart';
import 'package:deckhand/core/router.dart';
import 'package:deckhand/core/ssh/phone_key.dart';
import 'package:deckhand/core/ssh/ssh.dart';
import 'package:deckhand/core/ssh/ssh_commands.dart';
import 'package:deckhand/core/ssh/ssh_setup.dart';
import 'package:deckhand/core/storage/secure_store.dart';
import 'package:deckhand/features/terminal/paths.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';

import 'support.dart';

void main() {
  terminalTest('sets up a server from nothing, and only then opens a terminal', (b) async {
    await b.go(Routes.shell(mainServer));
    expect(find.text('How it works'), findsOneWidget);
    expect(find.text('192.0.2.10'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    final key = (await b.app.read(phoneKeysProvider).load())!;
    expect(find.text(key.publicKey), findsOneWidget);
    expect(b.ssh.hostKeyReads, 0);

    await b.tap('Connect');
    expect(find.text('Is this your server?'), findsOneWidget);
    expect(find.text(firstKey.fingerprint), findsOneWidget);
    expect(b.ssh.targets, isEmpty);
    await b.tap('Cancel');
    expect((await b.setup(mainServer))?.hostKey, isNull);

    await b.tap('Connect');
    await b.tap('Trust it');
    expect((await b.setup(mainServer))!.ready, isTrue);
    expect(b.ssh.shells, isEmpty);
    await b.tap('Open terminal');
    expect(b.ssh.shells, hasLength(1));
  });

  terminalTest('says what to do when the key is not allowed yet', (b) async {
    b.ssh.allowedKeys = {};
    await b.go(TerminalPaths.setup(mainServer));
    await b.tap('Connect');
    await b.tap('Trust it');
    expect(find.textContaining("doesn't accept this phone's key"), findsOneWidget);
    expect((await b.setup(mainServer))!.ready, isFalse);
    b.ssh.allowedKeys = null;
    // The fingerprint was confirmed already.
    await b.tap('Connect');
    expect(find.text('Is this your server?'), findsNothing);
    expect((await b.setup(mainServer))!.ready, isTrue);
  });

  terminalTest('with a password, the key is added to the server and the password is not kept', (b) async {
    b.ssh.allowedKeys = {};
    await b.go(TerminalPaths.setup(mainServer));
    Future<void> enter(String password) async {
      await b.tap('Use a password');
      await b.tester.enterText(find.byType(TextField).first, 'ssh.example.com');
      await b.tester.enterText(find.byType(TextField).last, password);
      await b.tap('Continue');
    }

    await enter('wrong');
    // Nothing is sent before the server is confirmed.
    expect(b.ssh.passwords, isEmpty);
    await b.tap('Trust it');
    expect(find.textContaining("didn't accept this password"), findsOneWidget);
    await enter('right');
    final setup = (await b.setup(mainServer))!;
    expect((setup.ready, setup.target.host), (true, 'ssh.example.com'));
    expect(setup.encode(), isNot(contains('right')));
    expect(b.ssh.passwords, ['wrong', 'right']);
  });

  terminalTest('the address is edited behind a button, and checked', (b) async {
    await b.go(TerminalPaths.setup(mainServer));
    await b.tap('Edit');
    final host = find.byType(TextField).first;
    await b.tester.enterText(host, 'example.com; reboot');
    await b.tap('Save');
    expect(find.text('Enter only a host name or an IP address.'), findsOneWidget);
    await b.tester.enterText(host, 'ssh.example.com');
    await b.tap('Save');
    expect((await b.setup(mainServer))!.target.host, 'ssh.example.com');
    expect(find.text('ssh.example.com'), findsOneWidget);
  });

  terminalTest('a changed server key is refused until it is reviewed', (b) async {
    await b.setUp(mainServer);
    b.ssh.hostKey = otherKey;
    await b.go(TerminalPaths.setup(mainServer));
    await b.tap('Test');
    await b.tap('Review the new key');
    expect(find.text('The key of this server changed'), findsOneWidget);
    expect(find.text(firstKey.fingerprint), findsWidgets);
    expect(find.text(otherKey.fingerprint), findsOneWidget);
    await b.tap('Cancel');
    expect((await b.setup(mainServer))!.hostKey, firstKey);

    await b.tap('Review the new key');
    b.gate.yes = false;
    await b.tap('Trust new key');
    expect((await b.setup(mainServer))!.hostKey, firstKey);
    b.gate.yes = true;
    await b.tap('Check');
    await b.tap('Trust new key');
    expect((await b.setup(mainServer))!.hostKey, otherKey);
  });

  terminalTest('removing takes the key off the server and forgets it here', (b) async {
    await b.setUp(mainServer);
    await b.go(TerminalPaths.setup(mainServer));
    await b.tap('Remove');
    await b.tap('Remove');
    await b.tester.drag(find.byType(Scrollable).first, const Offset(0, 5000));
    await settle(b.tester, rounds: 2);
    expect(b.ssh.commands.last, contains('authorized_keys'));
    expect(await b.setup(mainServer), isNull);
    final store = b.app.read(secureStoreProvider) as MemorySecureStore;
    expect(store.values.keys.where((k) => k.startsWith('ssh.server')), isEmpty);
    expect(find.text('How it works'), findsOneWidget);
  });

  terminalTest('keeps everything when the key could not be taken off', (b) async {
    await b.setUp(mainServer);
    b.ssh.answers['authorized_keys'] = const SshResult(1, '', '');
    await b.go(TerminalPaths.setup(mainServer));
    await b.tap('Remove');
    await b.tap('Remove');
    await b.tester.drag(find.byType(Scrollable).first, const Offset(0, 5000));
    await settle(b.tester, rounds: 2);
    expect(find.textContaining('Nothing changed'), findsOneWidget);
    expect((await b.setup(mainServer))!.ready, isTrue);
  });

  terminalTest('the phone key is replaced, and the old one can be taken off', (b) async {
    await b.setUp(mainServer);
    final old = (await b.app.read(phoneKeysProvider).load())!.publicKey;
    await b.go(TerminalPaths.setup(mainServer));
    b.gate.yes = false;
    await b.tap('Replace');
    expect(find.textContaining('root@server.example.com'), findsOneWidget);
    await b.tap(find.widgetWithText(AppButton, 'Make a new key'));
    expect((await b.app.read(phoneKeysProvider).load())!.publicKey, old);

    b.gate.yes = true;
    await b.tap('Replace');
    await b.tap(find.widgetWithText(AppButton, 'Make a new key'));
    final next = (await b.app.read(phoneKeysProvider).load())!.publicKey;
    expect(next, isNot(old));
    expect(find.text(next), findsOneWidget);
    expect(b.ssh.open, 0);
    expect((await b.setup(mainServer))!.ready, isFalse);

    await b.tap('How to remove it');
    expect(find.text('root@server.example.com'), findsOneWidget);
    expect(find.text(removeKeyCommand(old)), findsOneWidget);
    await b.tap('Done, forget this');
    expect(find.text('Old SSH access'), findsNothing);
    await b.tap('Connect');
    expect((await b.setup(mainServer))!.ready, isTrue);
  });

  terminalTest('after signing out, the sign-in page helps to take the key off', (b) async {
    await b.setUp(mainServer);
    await b.app.read(sessionProvider.notifier).signOut('test');
    await settle(b.tester);
    b.gate.yes = false;
    await b.tap('How to remove it');
    expect(find.text('root@server.example.com'), findsNothing);
    b.gate.yes = true;
    await b.tap('How to remove it');
    expect(find.text('root@server.example.com'), findsOneWidget);
  });

  terminalTest('live usage starts to work after the setup', (b) async {
    await b.go(Routes.server(mainServer));
    expect(b.ssh.targets, isEmpty);
    await b.setUp(mainServer);
    await settle(b.tester);
    expect(find.text('40%'), findsWidgets);
    expect(b.app.read(sshSetupProvider(mainServer)).value!.ready, isTrue);
  });
}
