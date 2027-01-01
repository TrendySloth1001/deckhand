import 'package:deckhand/core/ssh/ssh_connector.dart';
import 'package:deckhand/features/terminal/data/containers.dart';
import 'package:deckhand/features/terminal/data/input.dart';
import 'package:deckhand/features/terminal/data/servers.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/ssh/fake_ssh.dart';

void main() {
  test('Ctrl and Alt change the next key', () {
    String? ctrl(String s) => withModifiers(s, ctrl: true, alt: false);
    String? alt(String s) => withModifiers(s, ctrl: false, alt: true);
    expect(ctrl('c'), '\x03');
    expect(ctrl('C'), '\x03');
    expect(ctrl('['), '\x1b');
    expect(ctrl(' '), '\x00');
    expect(ctrl('/'), '\x1f');
    expect(ctrl('5'), '5');
    expect(ctrl('\x1b[D'), '\x1b[1;5D');
    expect(alt('\x1bOC'), '\x1b[1;3C');
    expect(alt('b'), '\x1bb');
    expect(withModifiers('x', ctrl: true, alt: true), '\x1b\x18');
    expect(withModifiers('x', ctrl: false, alt: false), isNull);
    // An answer from the terminal to a program is not a key.
    expect(ctrl('\x1b[12;40R'), isNull);
    expect(ctrl('two'), isNull);
  });

  test('pasted text cannot hide keystrokes or end the paste early', () {
    expect(cleanPaste('a\x1b[201~\nrm -rf x'), 'a[201~\rrm -rf x');
    expect(cleanPaste('a\x03b\x00c\x7f\x9b d\te'), 'abc d\te');
    expect(cleanPaste('a\r\nb\nc\rd'), 'a\rb\rc\rd');
    expect(runsOnPaste('ls -la'), isFalse);
    expect(runsOnPaste('ls\n'), isTrue);
    expect(lineCount('ls\n'), 1);
    expect(lineCount('a\nb\r\nc\n'), 3);
  });

  test('lists containers and leaves out names Docker would not allow', () {
    final c = parseContainers('$containersOutput\nnonsense\n{"Names":"b1,link/alias","Image":null}');
    expect(c.map((x) => x.name), ['b1', 'postgres-def', 'storefront-abc']);
    expect(c.last.status, 'Up 2 hours (healthy)');
  });

  group('what Coolify says about a server', () {
    TerminalServer server(Map<String, dynamic> j) => TerminalServer.fromJson({'uuid': 'u', 'name': 'n', ...j});

    test('gives an address that a phone can use', () {
      expect(server({'ip': '192.0.2.1', 'port': '2222', 'user': 'deploy'}).suggestion('c.example.com').port, 2222);
      for (final inside in ['host.docker.internal', 'localhost', '127.0.0.1']) {
        // A name mostly leads to a proxy, which carries no SSH.
        expect(server({'ip': inside}).suggestion('c.example.com').host, '');
        expect(server({'ip': inside}).suggestion('192.0.2.7').host, '192.0.2.7');
      }
    });

    test('helps to compare the key', () {
      expect(server({}).knows(firstKey), isNull);
      final s = server({
        'settings': {
          'ssh_host_key_fingerprints': ['${firstKey.fingerprint}=', 'SHA256:x'],
        },
      });
      expect(s.knows(firstKey), isTrue);
      expect(s.knows(const HostKey(type: 'ssh-rsa', fingerprint: 'SHA256:y')), isFalse);
    });
  });
}
