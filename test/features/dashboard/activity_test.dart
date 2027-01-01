import 'dart:async';

import 'package:deckhand/core/api/api_client.dart';
import 'package:deckhand/features/dashboard/data/deployments.dart';
import 'package:deckhand/features/dashboard/data/overview.dart';
import 'package:deckhand/features/dashboard/screens/activity_screen.dart';
import 'package:deckhand/features/dashboard/widgets/deploy_actions.dart';
import 'package:deckhand/features/shared_resource/shared_resource.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Deployment _deployment(String app) =>
    Deployment(uuid: 'of-$app', appName: app, appUuid: app, status: 'finished', createdAt: DateTime(2027));

class _Api implements DeploymentsApi {
  bool down = false;
  int asked = 0;
  final cancelled = Completer<void>();

  @override
  Future<({int total, List<Deployment> items})> ofApp(String appUuid, {int skip = 0, int take = 5}) async {
    asked++;
    if (appUuid == 'app24' && down) throw const ApiException(ApiErrorKind.offline, 'No connection.');
    return (total: 1, items: [_deployment(appUuid)]);
  }

  @override
  Future<List<Deployment>> running() async => const [];
  @override
  Future<void> cancel(String uuid) => cancelled.future;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Widget _app(_Api api, Widget home) => ProviderScope(
  retry: (_, _) => null,
  overrides: [
    deploymentsApiProvider.overrideWithValue(api),
    allResourcesProvider.overrideWith(
      (_) async => [
        // The last ones changed longest ago, so the first page doesn't have them.
        for (var i = 0; i < 25; i++)
          ResourceSummary(
            uuid: 'app$i',
            name: 'app$i',
            kind: ResourceKind.application,
            typeLabel: 'Application',
            updatedAt: DateTime(2027).subtract(Duration(days: i)),
          ),
      ],
    ),
  ],
  child: MaterialApp(
    theme: buildTheme(AppColors.from(accent: accents.first.color, brightness: Brightness.light)),
    home: Scaffold(body: home),
  ),
);

Future<void> _wait(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('an application outside the first page has an error with Retry, and survives a refresh', (tester) async {
    tester.view.physicalSize = const Size(500, 2500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = _Api()..down = true;
    await tester.pumpWidget(_app(api, const ActivityScreen()));
    await _wait(tester);
    tester.widget<AppSelect<String>>(find.byType(AppSelect<String>).last).onChanged!('app24');
    await _wait(tester);
    expect(find.byType(SkeletonList), findsNothing);
    expect(find.text('No connection'), findsOneWidget);

    api.down = false;
    await tester.tap(find.text('Try again'));
    await _wait(tester);
    expect(find.text('app24'), findsWidgets);
    expect(find.text('No connection'), findsNothing);
    expect(find.text('Recent'), findsOneWidget);

    await tester.widget<AppPage>(find.byType(AppPage)).onRefresh!();
    await _wait(tester);
    expect(find.byType(SkeletonList), findsNothing);
    expect(find.text('Recent'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('cancelling works when the row is gone before the answer', (tester) async {
    final api = _Api();
    final shown = ValueNotifier(true);
    Object? problem;
    await tester.pumpWidget(
      _app(
        api,
        ValueListenableBuilder(
          valueListenable: shown,
          builder: (_, yes, _) => !yes
              ? const SizedBox()
              : Consumer(
                  builder: (context, ref, _) => TextButton(
                    onPressed: () => cancelDeployment(context, ref, _deployment('app1')).catchError((Object e) {
                      problem = e;
                    }),
                    child: const Text('Stop it'),
                  ),
                ),
        ),
      ),
    );
    await tester.tap(find.text('Stop it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel deployment'));
    await tester.pumpAndSettle();
    shown.value = false;
    await tester.pump();
    api.cancelled.complete();
    await tester.pump();
    expect(problem, isNull);
  });
}
