import 'package:deckhand/core/ssh/ssh.dart';
import 'package:deckhand/features/shared_resource/shared_resource.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'support.dart';

void main() {
  appTest('adds and removes tags', (t) async {
    Future<List<Object?>> names() async => [
      for (final x in await t.ask((api) => api.getList('/databases/$postgres/tags'))) x['name'],
    ];
    await t.open(Routes.database(postgres, tab: 'manage'));
    final before = await names();
    await t.pressIn('Tags', 'Add');
    await t.type('Tag names', 'x');
    await t.press('Add');
    expect(find.textContaining('at least 2 characters'), findsOneWidget);
    await t.type('Tag names', 'blue green');
    await t.press('Add');
    expect(await names(), containsAll(['blue', 'green', ...before]));
    await t.tap(find.bySemanticsLabel('Remove blue'));
    expect(await names(), isNot(contains('blue')));
    await t.press('blue');
    expect(await names(), contains('blue'));
  });

  appTest('moves, clones and migrates', (t) async {
    await t.open(Routes.database(postgres, tab: 'manage'));
    await t.reveal(find.text('Move'));
    await t.tapText('Move');
    await t.tapText('Internal tools / development');
    await t.press('Move');
    final tools = await t.ask((api) => api.getObject('/projects/${id('projecttools')}/${id('envtoolsdevelopment')}'));
    expect(tools.objects('postgresqls').map((d) => d['uuid']), contains(postgres));

    await t.go(Routes.database(postgres, tab: 'manage'));
    await t.reveal(find.text('Clone'));
    await t.tapText('Clone');
    await t.type('Name', 'shop-copy');
    await t.press('Clone');
    final all = await t.ask((api) => api.getList('/databases'));
    expect(all.map((d) => d['name']), contains('shop-copy'));
    expect(find.text('shop-copy'), findsWidgets, reason: 'the copy is open');

    await t.go(Routes.database(postgres, tab: 'manage'));
    await t.reveal(find.text('Migrate'));
    await t.tapText('Migrate');
    await t.tap(find.byType(AppSelect<Object>));
    await t.tap(find.textContaining(' / ').hitTestable());
    await t.press('Stop and migrate');
    final edge = await t.ask((api) => api.getList('/servers/${id('serveredge')}/resources'));
    expect(edge.map((r) => r['uuid']), contains(postgres));
  });

  appTest('deletes a resource only after its name is typed', (t) async {
    await t.open(Routes.projects);
    await t.go(Routes.service(wiki, tab: 'manage'));
    await t.reveal(find.text('Delete service').last);
    await t.press('Delete service');
    await t.press('Delete');
    expect(find.byType(SheetBody), findsOneWidget, reason: 'the button waits for the name');
    await t.agree('team-wiki');
    await settle(t.tester, rounds: 20);
    final left = await t.ask((api) => api.getList('/services'));
    expect(left.map((s) => s['uuid']), isNot(contains(wiki)));
    expect(find.text('Projects'), findsWidgets);
  });

  appTest('shows logs, searches, pauses, and explains what is missing', (t) async {
    await t.open(Routes.application(shop, tab: 'logs'));
    LogView view() => t.tester.widget(find.byType(LogView));
    expect(view().lines.length, greaterThan(100));
    expect(view().lines.first.time, isNotNull);
    await t.tester.enterText(find.byType(EditableText).first, 'inventory');
    await t.tester.pump();
    expect(view().query, 'inventory');
    await t.icon('Pause');
    expect(find.byTooltip('Continue'), findsOneWidget);
    await t.icon('Log options');
    await t.tapText('Hide times');
    expect(view().showTime, isFalse);

    await t.ask((api) => api.post('/applications/$shop/stop'));
    await settle(t.tester, rounds: 20);
    await t.go(Routes.home);
    await t.go(Routes.application(shop, tab: 'logs'));
    expect(find.text('Not running'), findsOneWidget);
  });

  appTest('explains logs to a token that may not read them', (t) async {
    await t.open(Routes.database(postgres, tab: 'logs'), token: MockCoolify.readToken);
    expect(find.text("This token can't read logs"), findsOneWidget);
  });

  testWidgets('offers SSH setup, and shows only the containers of this resource', (tester) async {
    final ref = ResourceRef(kind: ResourceKind.database, uuid: postgres, name: 'db', serverUuid: id('servermain'));
    Future<void> show(bool ready) async {
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            sshReadyProvider.overrideWith((_, _) async => ready),
            usageProvider.overrideWith(
              (_, _) => Stream.value(
                UsageHistory(
                  containerSamples: [for (final m in [0, 1]) (at: DateTime(2027, 1, 1, 0, m), containers: [
                    ContainerUsage(name: postgres, cpuPercent: 12, memUsed: 50 << 20, memLimit: 100 << 20),
                    const ContainerUsage(name: 'someone-else'),
                  ])],
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: buildTheme(AppColors.from(accent: accents.first.color, brightness: Brightness.light)),
            home: Scaffold(body: SingleChildScrollView(child: ContainersSection(ref))),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    await show(false);
    expect(find.text('Set up SSH'), findsOneWidget);
    await show(true);
    expect(find.text(postgres), findsOneWidget);
    expect(find.text('someone-else'), findsNothing);
    expect(find.byTooltip('Open a terminal in $postgres'), findsOneWidget);
  });
}
