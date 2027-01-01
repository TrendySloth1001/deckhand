import 'dart:io';

import 'package:deckhand/features/shared_resource/shared_resource.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  const share = MethodChannel('dev.fluttercommunity.plus/share');
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('deckhand-test');
    messenger.setMockMethodCallHandler(paths, (_) async => temp.path);
  });
  tearDown(() async {
    messenger.setMockMethodCallHandler(paths, null);
    messenger.setMockMethodCallHandler(share, null);
    await temp.delete(recursive: true);
  });
  List<FileSystemEntity> files() => temp.listSync(recursive: true).whereType<File>().toList();

  test('a shared log is gone once it was shared', () async {
    String? sent;
    messenger.setMockMethodCallHandler(share, (call) async {
      final path = ((call.arguments as Map)['paths'] as List).single as String;
      expect(path, endsWith('/app.log'));
      sent = File(path).readAsStringSync();
      return '';
    });
    await shareLog('secret line', name: 'app.log');
    expect(sent, 'secret line');
    expect(files(), isEmpty);
  });

  test('also when sharing fails', () async {
    messenger.setMockMethodCallHandler(share, (_) async => throw PlatformException(code: 'no'));
    await expectLater(shareLog('secret line', name: 'app.log'), throwsA(anything));
    expect(files(), isEmpty);
  });
}
