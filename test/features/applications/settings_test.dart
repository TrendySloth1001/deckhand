import 'dart:convert';

import 'package:deckhand/core/auth/app_lock.dart';
import 'package:deckhand/features/applications/data/application.dart';
import 'package:deckhand/features/applications/data/compose.dart';
import 'package:deckhand/features/applications/data/save.dart';
import 'package:deckhand/features/applications/widgets/compose_domains.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  test('form values become what the API takes', () {
    expect(applicationBody({'limits_memory': null, 'description': null}), {'limits_memory': '0', 'description': null});
    expect(applicationBody({'site_type': 'spa'}), {'is_static': true, 'is_spa': true});
    expect(applicationBody({'build_pack': 'static'}), {
      'build_pack': 'static',
      'is_static': false,
      'ports_exposes': '80',
    });
    expect(applicationBody({'custom_labels': 'a=b'}), {'custom_labels': 'YT1i'});
  });

  test('service names are read from a Compose file', () {
    const yaml =
        'version: "3"\nservices:\n  # main\n  web:\n    image: a\n    ports:\n      - 80\n  "db":\n    image: b\nvolumes:\n  data: {}\n';
    expect(composeServiceImages(yaml), {'web': 'a', 'db': 'b'});
  });

  test('a domain keeps its own port when the list is saved again', () {
    final app = AppInfo({
      'fqdn': 'https://a.example.com,https://b.example.com/api',
      'domain_port_overrides': {'https://b.example.com/api': 8080},
    });
    expect(app.domains.map(app.ports.put), ['https://a.example.com', 'https://b.example.com:8080/api']);
  });

  test('labels are shown as text, however Coolify stored them', () {
    String? shown(String? labels) => AppInfo({'custom_labels': labels}).values['custom_labels'] as String?;
    expect(shown(base64Encode(utf8.encode('traefik.enable=true\na=é'))), 'traefik.enable=true\na=é');
    for (final plain in ['traefik.enable=true\na=b', 'foo=', 'abcd', null]) {
      expect(shown(plain), plain);
    }
  });

  test('domains saved under an older name belong to the service of the file', () {
    const yaml = 'services:\n  my-app:\n    image: a\n  web:\n    image: postgres:17\n';
    final app = AppInfo({
      'build_pack': 'dockercompose',
      'docker_compose_raw': yaml,
      'docker_compose_domains':
          '{"my_app":{"domain":"https://a.example.com","redirect":"www"},"gone":{"domain":"https://b.example.com"},"old":{"domain":""}}',
    });
    final [mine, web, gone] = app.composeServices;
    expect(
      (mine.name, mine.domains.single, mine.redirect, mine.inFile),
      ('my-app', 'https://a.example.com', 'www', true),
    );
    expect((web.name, web.isDatabase), ('web', true));
    expect((gone.name, gone.inFile), ('gone', false));
  });

  test('two services whose names only differ in the dash stay apart', () {
    const yaml = 'services:\n  my-app:\n    image: a\n  my_app:\n    image: b\n';
    final all = composeServicesOf(yaml, parseComposeDomains({'my_app': 'https://a.example.com'}));
    expect([for (final s in all) (s.name, s.domains.length)], [('my-app', 0), ('my_app', 1)]);
  });

  test('settings that are part of the labels make Coolify write new ones', () {
    AppInfo app({bool managed = true, String pack = 'static'}) => AppInfo({
      'build_pack': pack,
      'noindex_domains': ['https://a.example.com'],
      'settings': {'is_container_label_readonly_enabled': managed},
    });
    const change = {'redirect': 'www'};
    expect(withNewLabels(app(), change), {
      'redirect': 'www',
      'noindex_domains': ['https://a.example.com'],
    });
    expect(withNewLabels(app(), {'name': 'x'}), {'name': 'x'});
    expect(withNewLabels(app(managed: false), change), change);
    expect(withNewLabels(app(pack: 'dockercompose'), change), change);
  });

  test('domains that Coolify silently left out are noticed', () {
    AppInfo app(String fqdn) => AppInfo({'fqdn': fqdn});
    const a = 'https://a.example.com', b = 'https://b.example.com';
    expect(ignoredDomains(app(a), app(a), {'domains': '$a,$b'}), contains('no proxy'));
    expect(ignoredDomains(app(a), app('$a,$b'), {'domains': '$a,$b'}), null);
    // Only written differently, so there was nothing to change.
    expect(ignoredDomains(app(a), app(a), {'domains': 'https://A.example.com/'}), null);
    final compose = AppInfo({
      'build_pack': 'dockercompose',
      'docker_compose_domains': {
        'web': {'domain': a},
      },
    });
    const sent = [
      {'name': 'web', 'domain': '$a:3000'},
      {'name': 'gone', 'domain': b},
    ];
    expect(ignoredDomains(compose, compose, {'docker_compose_domains': sent}), contains('of gone'));
  });

  appTest('settings open as rows, and an edit saves and asks for a redeploy', settingsPath('appstorefront', 'limits'), (
    tester,
    t,
  ) async {
    expect(find.text('1g'), findsOneWidget);
    expect(find.byType(AppTextField), findsNothing);
    await t.edit('Memory');
    await t.type('Memory limit', 'lots');
    await t.tapButton('Save');
    expect(find.textContaining('Use a number with b, k, m or g'), findsOneWidget);
    await t.type('Memory limit', '2g');
    await t.tapButton('Save');
    expect((await t.app('appstorefront'))['limits_memory'], '2g');
    expect(find.text('2g'), findsOneWidget);
    expect(find.text('Your changes are saved. Redeploy to use them.'), findsOneWidget);
    await t.tapButton('Redeploy');
    final d = await t.ask((api) => api.getObject('/deployments/applications/${uid('appstorefront')}'));
    expect(d['deployments'][0]['status'], isIn(['queued', 'in_progress', 'finished']));
    await openAgain(t, settingsPath('appstorefront', 'limits'));
    expect(find.text('Your changes are saved. Redeploy to use them.'), findsNothing);
  });

  appTest('a name that Coolify refuses stays in the form', settingsPath('appstorefront', 'general'), (tester, t) async {
    await t.edit('Application details');
    await t.type('Name', 'ab');
    await t.tapButton('Save');
    expect(find.textContaining('at least 3 characters'), findsOneWidget);
    await t.type('Name', 'shop window');
    await t.tapButton('Save');
    expect((await t.app('appstorefront'))['name'], 'shop window');
    // A name needs no redeploy.
    expect(find.textContaining('Redeploy to use'), findsNothing);
  });

  appTest('a domain that is in use can be saved anyway', settingsPath('appstorefront', 'domains'), (tester, t) async {
    await t.tapButton('Add');
    await t.type('Domain', 'https://checkout.example.com');
    await t.tapButton('Add');
    expect(find.text('Domain already in use'), findsOneWidget);
    expect(find.textContaining('checkout-api'), findsOneWidget);
    expect((await t.app('appstorefront'))['fqdn'], isNot(contains('checkout')));
    await t.tapButton('Save anyway');
    expect((await t.app('appstorefront'))['fqdn'], endsWith(',https://checkout.example.com'));
    await t.tapText('https://www.shop.example.com');
    await t.tapText('Remove');
    await t.tapButton('Remove');
    expect((await t.app('appstorefront'))['fqdn'], 'https://shop.example.com,https://checkout.example.com');
  });

  appTest('domains of a Compose application belong to its services', settingsPath('appreports', 'domains'), (
    tester,
    t,
  ) async {
    expect(find.text('HTTP basic authentication'), findsNothing);
    await t.tapText('mail-view');
    await t.tapButton('Save');
    await t.tapText('web');
    await t.type('Domains', 'https://reports.example.com\nhttps://numbers.example.com');
    await t.tapButton('Save');
    final app = AppInfo(await t.app('appreports'));
    expect(app.composeServices.firstWhere((s) => s.name == 'web').domains, [
      'https://reports.example.com',
      'https://numbers.example.com',
    ]);
    // It was saved under an older name, mail_view, with a port of its own.
    final mail = app.composeServices.firstWhere((s) => s.name == 'mail-view');
    expect(app.json['docker_compose_domains'], isNot(contains('mail_view')));
    expect(mail.withPorts(app.ports).domains, ['https://mail.reports.example.com:8025']);
  });

  appTest('labels are sent encoded and read back as text', settingsPath('appstorefront', 'container'), (
    tester,
    t,
  ) async {
    await t.show(find.text('Label management'));
    await t.edit('Labels');
    await t.tapText('Managed by Coolify (auto-generated)');
    await t.tapText('Managed by hand');
    await t.tapButton('Save');
    await t.edit('Labels');
    await t.type('Active labels', 'traefik.enable=false');
    await t.tapButton('Save');
    final saved = await t.app('appstorefront');
    expect(saved['custom_labels'], base64Encode(utf8.encode('traefik.enable=false')));
    await t.tap(find.byTooltip('Show Active labels'));
    expect(find.text('traefik.enable=false'), findsOneWidget);
  });

  testWidgets('domains without a service in the file are only dropped after asking', (tester) async {
    final sent = <List<Json>>[];
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildTheme(AppColors.from(accent: accents.first.color, brightness: Brightness.light)),
          home: Scaffold(
            body: ComposeDomainsSection(
              services: const [
                ComposeService('web', ['https://a.example.com'], null),
                ComposeService('gone', ['https://b.example.com'], null, inFile: false),
              ],
              onSave: (all) async => sent.add(all),
            ),
          ),
        ),
      ),
    );
    Future<void> press(Finder finder) async {
      await tester.tap(finder);
      // The Save button keeps turning behind the question, so the page never settles.
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    expect(find.textContaining('Not in the Compose file'), findsOneWidget);
    await press(find.text('web'));
    await press(find.widgetWithText(AppButton, 'Save'));
    expect(find.textContaining('gone: https://b.example.com'), findsOneWidget);
    await press(find.widgetWithText(AppButton, 'Cancel').last);
    expect(sent, isEmpty);
    await press(find.widgetWithText(AppButton, 'Save'));
    await press(find.widgetWithText(AppButton, 'Save anyway'));
    expect(sent.single.map((s) => s['name']), ['web']);
  });

  appTest('hand-made labels can be added to without losing the old ones', settingsPath('appstorefront', 'container'), (
    tester,
    t,
  ) async {
    await t.show(find.text('Label management'));
    expect(find.textContaining('traefik.enable=true'), findsNothing);
    await t.edit('Labels');
    await t.tapText('Managed by Coolify (auto-generated)');
    await t.tapText('Managed by hand');
    await t.tapButton('Save');
    await t.edit('Labels');
    final field = tester.widget<EditableText>(
      find.descendant(
        of: find.byWidgetPredicate((w) => w is AppTextField && w.label == 'Active labels'),
        matching: find.byType(EditableText),
      ),
    );
    expect(field.controller.text, startsWith('traefik.enable=true\n'));
    await t.type('Active labels', '${field.controller.text}\nmine=1');
    await t.tapButton('Save');
    final labels = utf8.decode(base64.decode((await t.app('appstorefront'))['custom_labels'] as String));
    expect(labels, allOf(startsWith('traefik.enable=true\n'), endsWith('\nmine=1')));
  });

  appTest('a new redirect is in the proxy labels at once', settingsPath('appstorefront', 'domains'), (tester, t) async {
    await t.show(find.text('www redirect'));
    await t.edit('Redirects');
    await t.tapText('Redirect to non-www');
    await t.tapText('Redirect to www');
    await t.tapButton('Save');
    final app = await t.app('appstorefront');
    expect(app['redirect'], 'www');
    expect(app['custom_labels'], contains('redirect-to-www.'));
  });

  appTest(
    'on a server without a proxy, a domain that is not saved is not called saved',
    settingsPath('appstorefront', 'domains'),
    (tester, t) async {
      await t.ask((api) async {
        final [server, ...] = await api.getList('/applications/${uid('appstorefront')}/destinations');
        await api.patch('/servers/${server['server_uuid']}', body: {'proxy_type': 'none'});
      });
      await t.tapButton('Add');
      await t.type('Domain', 'https://new.example.com');
      await t.tapButton('Add');
      expect(find.textContaining('Coolify kept the old domains'), findsOneWidget);
      expect(find.text('Saved'), findsNothing);
    },
  );

  appTest('files that can hold passwords stay hidden until you say who you are', settingsPath('appreports', 'build'), (
    tester,
    t,
  ) async {
    await t.show(find.text('As deployed'));
    expect(find.textContaining('services:'), findsNothing);
    t.answeredBy(Stranger());
    await t.tap(find.byTooltip('Show As deployed'));
    expect(find.textContaining('services:'), findsNothing);
    t.answeredBy(NoAuth());
    await t.tap(find.byTooltip('Show As deployed'));
    expect(find.textContaining('services:'), findsOneWidget);

    final stranger = Stranger();
    t.answeredBy(stranger);
    t.container.read(appLockProvider.notifier).lock();
    t.answeredBy(NoAuth());
    await t.container.read(appLockProvider.notifier).unlock();
    t.answeredBy(stranger);
    await openAgain(t, settingsPath('appimporter', 'build'));
    await t.show(find.text('Dockerfile').last);
    await t.edit('Dockerfile');
    expect(stranger.asked, ['Edit dockerfile']);
    expect(find.byType(AppTextField), findsNothing);
  });

  appTest('the build type decides which fields there are', settingsPath('appstorefront', 'build'), (tester, t) async {
    expect(find.text('Install command'), findsOneWidget);
    expect(find.text('Dockerfile location'), findsNothing);
    await t.edit('Build');
    await t.tapText('Nixpacks (deprecated)');
    await t.tapText('Dockerfile');
    await t.tapButton('Save');
    expect((await t.app('appstorefront'))['build_pack'], 'dockerfile');
    expect(find.text('Dockerfile location'), findsOneWidget);
    expect(find.text('Install command'), findsNothing);
  });

  appTest('the Git source can be changed', settingsPath('appstorefront', 'source'), (tester, t) async {
    expect(find.text('example-deployer (GitHub)'), findsOneWidget);
    await t.tapButton('Change');
    await t.tapText('Public GitHub (GitHub)');
    expect(find.text('Change the Git source?'), findsOneWidget);
  });

  appTest('a webhook secret can be made for a repository without a Git app', settingsPath('appguides', 'webhooks'), (
    tester,
    t,
  ) async {
    expect(find.textContaining('/webhooks/source/github/events/manual'), findsOneWidget);
    expect(find.text('FAKE-github-webhook'), findsNothing);
    await t.tapButton('Generate');
    await t.tapText('GitHub');
    await t.tapButton('Make secret');
    expect((await t.app('appguides'))['manual_webhook_secret_github'], hasLength(40));
  });

  appTest(
    'without read:sensitive, hidden settings say so',
    settingsPath('appstorefront', 'build'),
    token: MockCoolify.deployToken,
    (tester, t) async {
      expect(find.text('Hidden from your token'), findsWidgets);
      await t.edit('Build');
      await t.type('Base directory', '/web');
      await t.tapButton('Save');
      final app = await t.app('appstorefront');
      expect(app['base_directory'], '/web');
      expect(app['install_command'], 'npm ci');
    },
  );

  appTest(
    'a token that can only read gets a plain answer',
    settingsPath('appstorefront', 'general'),
    token: MockCoolify.readToken,
    (tester, t) async {
      await t.edit('Application details');
      await t.type('Name', 'other name');
      await t.tapButton('Save');
      expect(find.textContaining('permission'), findsOneWidget);
      expect((await t.app('appstorefront'))['name'], 'storefront');
    },
  );
}
