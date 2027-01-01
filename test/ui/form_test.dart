import 'package:deckhand/core/api/api_client.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const _fields = [FieldSpec('name', 'Name'), FieldSpec('password', 'Password', kind: FieldKind.secret)];

/// A settings section that reads its repository when it saves, as the real ones do.
class _Settings extends ConsumerWidget {
  const _Settings(this.saved);
  final List<Object> saved;
  static final repository = Provider((_) => 'repository');
  @override
  Widget build(BuildContext context, WidgetRef ref) => EditableSection(
        title: 'General',
        fields: const [FieldSpec('name', 'Name')],
        values: const {'name': 'shop'},
        onSave: (v) async => saved.add((ref.read(repository), v)),
      );
}

Future<void> _editAndSave(WidgetTester tester, Future<void> Function() meanwhile) async {
  await tester.tap(find.text('Edit'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'shop two');
  await meanwhile();
  await tester.tap(find.text('Save'));
  await tester.pumpAndSettle();
}

void main() {
  group('a form with a saved secret', () {
    EditableSection section(String? password) =>
        EditableSection(title: 'Credentials', fields: _fields, values: {'name': 'a', 'password': password}, onSave: (_) async {});

    testWidgets('opens only after the owner confirms', (tester) async {
      final auth = FakeAuth(false);
      await show(tester, section('example-secret'), auth: auth);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(auth.asked, ['Edit credentials']);
      expect(find.byType(TextField), findsNothing);

      auth.answer = true;
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNWidgets(2));
    });

    testWidgets('opens at once when no secret is saved yet', (tester) async {
      final auth = FakeAuth(false);
      await show(tester, section(null), auth: auth);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(auth.asked, isEmpty);
      expect(find.byType(TextField), findsNWidgets(2));
    });
  });

  testWidgets('a form still saves after a reload failed and recovered behind it', (tester) async {
    final saved = <Object>[];
    final value = ValueNotifier<AsyncValue<int>>(const AsyncData(1));
    addTearDown(value.dispose);
    await show(tester, ValueListenableBuilder(
      valueListenable: value,
      builder: (_, v, _) => AsyncView(value: v, onRetry: () {}, data: (_) => _Settings(saved)),
    ));
    await _editAndSave(tester, () async {
      // ignore: invalid_use_of_internal_member
      value.value = const AsyncError<int>(ApiException(ApiErrorKind.server, 'Coolify did not answer.'), StackTrace.empty).copyWithPrevious(const AsyncData(1));
      await tester.pump();
      expect(find.textContaining('Showing what was loaded before', skipOffstage: false), findsOneWidget);
      value.value = const AsyncData(2);
      await tester.pump();
    });
    expect(find.text('Something went wrong.'), findsNothing);
    expect('$saved', '[(repository, {name: shop two})]');
  });

  testWidgets('a form still saves when the keyboard pushes its section out of the list', (tester) async {
    final saved = <Object>[];
    await show(tester, AppPage(title: 'Page', children: [const SizedBox(height: 620), _Settings(saved)]), bare: true);
    await _editAndSave(tester, () async {
      tester.view.viewInsets = const FakeViewPadding(bottom: 560);
      await tester.pumpAndSettle();
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
    });
    expect(saved, hasLength(1));
  });

  testWidgets('showing one secret never shows the one that takes its place', (tester) async {
    Widget section(bool more) => EditableSection(title: 'Keys', fields: [
          FieldSpec('first', 'First', kind: FieldKind.secret, visibleWhen: (_) => more),
          const FieldSpec('second', 'Second', kind: FieldKind.secret),
        ], values: const {'first': 'example-one', 'second': 'example-two'});
    await show(tester, section(false));
    await tester.tap(find.byTooltip('Show Second'));
    await tester.pumpAndSettle();
    expect(find.text('example-two'), findsOneWidget);
    await show(tester, section(true));
    expect(find.text('example-one'), findsNothing);
  });

  testWidgets('copying a secret file is treated as copying a secret', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      if (call.method == 'Clipboard.getData') return {'text': copied.last};
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await show(tester, const DetailRow('Compose file', 'password: example', secret: true, code: true));
    await tester.tap(find.byTooltip('Show Compose file'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Copy'));
    await tester.pump();
    await tester.pump();
    expect(copied, ['password: example']);
    expect(find.textContaining('Cleared from the clipboard'), findsOneWidget);
    await tester.pump(const Duration(minutes: 1, seconds: 5));
    expect(copied.last, '');
  }, variant: const TargetPlatformVariant({TargetPlatform.macOS}));
}
