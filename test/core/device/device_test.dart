import 'dart:io';

import 'package:deckhand/core/device/phone_channel.dart';
import 'package:deckhand/core/device/secure_clipboard.dart';
import 'package:deckhand/core/device/steady_clock.dart';
import 'package:deckhand/core/device/temp_files.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  void answer(MethodChannel channel, Future<Object?> Function(MethodCall)? by) {
    messenger.setMockMethodCallHandler(channel, by);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  setUp(() => debugHasPhoneChannel = true);
  tearDown(() => debugHasPhoneChannel = null);

  test('a secret is copied by the phone itself, with a time limit', () async {
    final calls = <MethodCall>[], plain = <MethodCall>[];
    answer(phoneChannel, (c) async {
      calls.add(c);
      return null;
    });
    answer(SystemChannels.platform, (c) async {
      plain.add(c);
      return null;
    });
    await copySensitive('hunter2');
    expect(calls.single.method, 'copySensitive');
    expect(calls.single.arguments, {'text': 'hunter2', 'seconds': 60});
    expect(plain, isEmpty);
  });

  for (final phone in [true, false]) {
    testWidgets('without native code (phone: $phone) the clipboard is still cleared, but only of the secret', (
      tester,
    ) async {
      debugHasPhoneChannel = phone;
      var clipboard = '';
      answer(phoneChannel, (_) async => throw PlatformException(code: 'no'));
      answer(SystemChannels.platform, (c) async {
        if (c.method == 'Clipboard.setData') clipboard = (c.arguments as Map)['text'] as String;
        return c.method == 'Clipboard.getData' ? {'text': clipboard} : null;
      });
      await copySensitive('hunter2');
      expect(clipboard, 'hunter2');
      await tester.pump(clipboardTime);
      await tester.pump();
      expect(clipboard, '');
      await copySensitive('hunter2');
      clipboard = 'something else';
      await tester.pump(clipboardTime);
      await tester.pump();
      expect(clipboard, 'something else');
      debugHasPhoneChannel = null;
    });
  }

  test('the steady clock asks the phone, and has no time when the phone has none', () async {
    final app = ProviderContainer();
    addTearDown(app.dispose);
    answer(phoneChannel, (c) async => c.method == 'uptime' ? 90000 : null);
    expect(await app.read(steadyClockProvider)(), const Duration(seconds: 90));
    answer(phoneChannel, (c) async => throw PlatformException(code: 'no'));
    expect(await app.read(steadyClockProvider)(), null);
  });

  group('temporary files', () {
    late Directory temp;
    setUp(() {
      temp = Directory.systemTemp.createTempSync('deckhand-test');
      addTearDown(() => temp.deleteSync(recursive: true));
      answer(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => temp.path);
    });
    List<FileSystemEntity> files() => temp.listSync(recursive: true).whereType<File>().toList();

    test('exist only while they are used, also when that fails', () async {
      await withTempFile('../a b.log', 'secret', (path) async {
        expect(path, endsWith('.._a_b.log'));
        expect(path, startsWith('${temp.path}/deckhand/'));
        expect(File(path).readAsStringSync(), 'secret');
      });
      expect(files(), isEmpty);
      await expectLater(withTempFile('a.log', 'secret', (_) async => throw StateError('no')), throwsStateError);
      expect(files(), isEmpty);
    });

    test('left behind are wiped, and nothing else is', () async {
      for (final f in ['deckhand/x/a.log', 'share_plus/b.log', 'file_picker/1/dump.sql', 'other/keep']) {
        File('${temp.path}/$f')
          ..createSync(recursive: true)
          ..writeAsStringSync('x');
      }
      await wipeTempFiles();
      expect([for (final f in files()) f.path], ['${temp.path}/other/keep']);
    });
  });
}
