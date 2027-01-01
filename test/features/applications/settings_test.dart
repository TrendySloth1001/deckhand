import 'package:deckhand/features/applications/data/application.dart';
import 'package:deckhand/features/applications/data/save.dart';
import 'package:deckhand/ui/ui.dart';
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
    expect(composeServiceNames(yaml), ['web', 'db']);
  });

  test('a domain keeps its own port when the list is saved again', () {
    final app = AppInfo({
      'fqdn': 'https://a.example.com,https://b.example.com/api',
      'domain_port_overrides': {'https://b.example.com/api': 8080},
    });
    expect(app.domains.map(app.withPort), ['https://a.example.com', 'https://b.example.com:8080/api']);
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
    await t.tapText('web');
    await t.type('Domains', 'https://reports.example.com\nhttps://numbers.example.com');
    await t.tapButton('Save');
    final app = AppInfo(await t.app('appreports'));
    expect(app.composeServices.firstWhere((s) => s.name == 'web').domains, [
      'https://reports.example.com',
      'https://numbers.example.com',
    ]);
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
    expect((await t.app('appstorefront'))['custom_labels'], 'traefik.enable=false');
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
