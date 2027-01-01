import 'package:deckhand/core/api/providers.dart';
import 'package:deckhand/core/auth/session.dart';
import 'package:deckhand/core/router.dart';
import 'package:deckhand/features/connect/sign_in_screen.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/mock/mock_coolify.dart';
import '../../support/app.dart';
import 'support.dart';

/// Signs in to another Coolify through the screen, called Second.
Future<MockCoolify> addSecond(WidgetTester tester) async {
  final other = (await tester.runAsync(() => MockCoolify.start(speed: 50)))!;
  addTearDown(() => tester.runAsync(other.stop));
  await tap(tester, button('Add'));
  await type(tester, 'Address', other.url);
  await type(tester, 'API token', MockCoolify.deployToken);
  await type(tester, 'Name (optional)', 'Second');
  await tap(tester, button('Connect'), rounds: 16);
  return other;
}

Future<void> openConnections(WidgetTester tester, Phone phone) async {
  phone.app.read(routerProvider).go('/more/connections');
  await settle(tester);
}

void main() {
  phoneTest('adds a second Coolify, and switches between them', (tester, phone) async {
    final other = await addSecond(tester);
    expect(phone.session.connections, hasLength(2));
    expect(phone.session.active!.baseUrl, other.url);

    await openConnections(tester, phone);
    await tap(tester, find.text('Test Coolify'));
    await tap(tester, find.text('Switch to this'));
    expect(phone.session.active!.id, 'test');
    expect(phone.app.read(routerProvider).state.uri.path, Routes.home);
    // Requests go to the first Coolify again, and the choice is kept.
    await tester.runAsync(other.stop);
    expect(await tester.runAsync(() => phone.app.read(apiProvider).get('/version')), '4.1.2');
    expect(phone.stored, contains('"activeId":"test"'));
  });

  phoneTest('renames, and the next page still opens', (tester, phone) async {
    phone.app.read(routerProvider).go('/more/team');
    await settle(tester);
    await openConnections(tester, phone);
    await tap(tester, find.text('Test Coolify'));
    await tap(tester, find.text('Rename'));
    await type(tester, 'Name', 'Staging');
    await tap(tester, button('Save'));
    expect(phone.session.active!.name, 'Staging');
    expect(phone.session.active!.token, MockCoolify.rootToken);
    phone.app.read(routerProvider).go('/more/about');
    await settle(tester);
    expect(find.text('4.1.2'), findsOneWidget);
  });

  phoneTest('replaces the token only with one that works', (tester, phone) async {
    await tap(tester, find.text('Test Coolify'));
    await tap(tester, find.text('Replace the token'));
    await type(tester, 'New API token', '9|wrong-token');
    await tap(tester, button('Save'));
    expect(find.textContaining("didn't accept this token"), findsOneWidget);
    expect(phone.session.active!.token, MockCoolify.rootToken);
    await type(tester, 'New API token', MockCoolify.readToken);
    await tap(tester, button('Save'));
    expect(phone.session.active!.token, MockCoolify.readToken);
    expect(phone.stored, isNot(contains(MockCoolify.rootToken)));
  });

  phoneTest('signing out explains the token, asks first, and forgets it', (tester, phone) async {
    await tap(tester, find.text('Test Coolify'));
    await tap(tester, find.text('Sign out'));
    expect(find.textContaining('until you revoke it in Coolify'), findsOneWidget);
    await tap(tester, button('Cancel'));
    expect(phone.session.connections, hasLength(1));

    final calls = catchCalls(tester, 'plugins.flutter.io/url_launcher', answer: true);
    await tap(tester, find.text('Test Coolify'));
    await tap(tester, find.text('Sign out'));
    await tap(tester, find.byType(AppSwitchRow));
    await tap(tester, button('Sign out'));
    expect(phone.session.connections, isEmpty);
    expect(phone.stored, isNot(contains(MockCoolify.rootToken)));
    expect(find.byType(SignInScreen), findsOneWidget);
    final launch = calls.firstWhere((c) => c.method == 'launch');
    expect((launch.arguments as Map)['url'], '${phone.mock.url}/security/api-tokens');
  });

  phoneTest('signing out of one leaves the other in use', (tester, phone) async {
    await addSecond(tester);
    await openConnections(tester, phone);
    await tap(tester, find.text('Second'));
    await tap(tester, find.text('Sign out'));
    await tap(tester, button('Sign out'));
    expect(phone.session.connections.single.id, 'test');
    expect(phone.session.active!.id, 'test');
    expect(find.byType(SignInScreen), findsNothing);
    expect(phone.app.read(routerProvider).state.uri.path, Routes.home);
  });

  phoneTest('storage that cannot be read means signing in again', (tester, phone) async {
    await phone.corrupt();
    phone.app.invalidate(sessionProvider);
    await settle(tester);
    expect(find.byType(SignInScreen), findsOneWidget);
  });
}
