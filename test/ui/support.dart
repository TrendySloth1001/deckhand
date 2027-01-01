import 'package:deckhand/core/auth/app_lock.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Says yes or no, and counts how often it was asked.
class FakeAuth implements DeviceAuth {
  FakeAuth([this.answer = true]);
  bool answer;
  final asked = <String>[];
  @override
  Future<bool> available() async => true;
  @override
  Future<bool> confirm(String reason) async {
    asked.add(reason);
    return answer;
  }
}

final testColors = AppColors.from(accent: accents.first.color, brightness: Brightness.light);

/// Draws [child] alone, in the app's theme.
Future<void> show(WidgetTester tester, Widget child, {Size size = const Size(390, 844), double textScale = 1, DeviceAuth? auth, bool bare = false}) async {
  await _loadFonts();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(ProviderScope(
    overrides: [deviceAuthProvider.overrideWithValue(auth ?? FakeAuth())],
    child: MaterialApp(theme: buildTheme(testColors), home: bare ? child : Scaffold(body: child)),
  ));
}

bool _fonts = false;

/// The app's own letters: the ones tests use by default are much wider.
Future<void> _loadFonts() async {
  if (_fonts) return;
  _fonts = true;
  for (final (family, files) in const [
    ('Geist', ['Geist-400', 'Geist-500', 'Geist-600']),
    ('GeistMono', ['GeistMono-400', 'GeistMono-600']),
  ]) {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(rootBundle.load('assets/fonts/$f.ttf'));
    }
    await loader.load();
  }
}
