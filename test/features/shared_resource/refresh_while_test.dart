import 'package:deckhand/core/api/api_client.dart';
import 'package:deckhand/features/shared_resource/shared_resource.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// Runs through [answers] and returns how many requests were made in two minutes.
  Future<int> requests(WidgetTester tester, List<Object> answers) async {
    var asked = 0;
    final provider = FutureProvider.autoDispose<bool>(
      (ref) => ref.refreshWhile(() async {
        final answer = answers[asked++];
        return answer is bool ? answer : throw answer;
      }, changing: (running) => running),
    );
    final app = ProviderContainer(retry: (_, _) => null);
    app.listen(provider, (_, _) {});
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    app.dispose();
    return asked;
  }

  const lost = ApiException(ApiErrorKind.offline, 'No connection.');
  const gone = ApiException(ApiErrorKind.notFound, 'Not found.');

  testWidgets('goes on after a lost request, until it has ended', (tester) async {
    expect(await requests(tester, [true, lost, lost, true, false]), 5);
  });
  testWidgets('stops when the next answer would be the same', (tester) async {
    expect(await requests(tester, [true, gone]), 2);
  });
}
