import 'package:dartssh2/dartssh2.dart';
import 'package:deckhand/core/api/providers.dart';
import 'package:deckhand/core/router.dart';
import 'package:deckhand/features/servers/data/cloud.dart';
import 'package:deckhand/features/servers/data/keygen.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter/material.dart';

import 'support.dart';

const _small = Size(320, 640);

void main() {
  test('a generated key is a valid OpenSSH key, and new each time', () async {
    final a = await generatePrivateKey('coolify'), b = await generatePrivateKey('coolify');
    expect(a, startsWith('-----BEGIN OPENSSH PRIVATE KEY-----'));
    expect(SSHKeyPair.fromPem(a).single.type, 'ssh-ed25519');
    expect(a, isNot(b));
  });

  test('prices say what is paid, and when', () {
    expect(const CloudPrice(4.5101, 'EUR').text, '€4.51 a month');
    expect(const CloudPrice(10, 'EUR').plusPercent(20).text, '€12.00 a month');
    expect(const CloudPrice(12.99, 'USD', first: 8.99).text, r'$8.99 for the first month, then $12.99 a month');
  });

  appTest('connects a server by address', Routes.servers, (tester, app) async {
    await tester.hit(find.byTooltip('New server'));
    await tester.hit('IP address or domain');
    await tester.hit('Add server');
    expect(find.text('IP address or domain is needed.'), findsOneWidget);
    await tester.fill('IP address or domain *', '192.0.2.77');
    await tester.hit(find.text('Choose').first);
    await tester.hit('apps-main key');
    await tester.fill('Name', 'second-box');
    await tester.hit('Add server');
    final list = await tester.askList(app, '/servers');
    expect(list.map((s) => s['name']), contains('second-box'));
    expect(find.text('second-box'), findsWidgets);
  });

  for (final p in CloudProvider.values) {
    appTest('creates a ${p.label} server only after the price is confirmed', '/servers/new/${p.name}', (
      tester,
      app,
    ) async {
      await tester.go(app, '/servers/new/${p.name}');
      await tester.hit('Create server');
      expect(find.text('Choose one.'), findsNWidgets(4));
      final (place, size, image) = switch (p) {
        CloudProvider.hetzner => ('Exampletown, XX', 'Small', 'Ubuntu 24.04'),
        CloudProvider.digitalocean => ('Exampletown 1', 's-2vcpu-4gb', 'Ubuntu 24.04 (LTS) x64'),
        CloudProvider.vultr => ('Exampletown, XX', 'vc2-2c-4gb', 'Ubuntu 24.04 LTS x64'),
        CloudProvider.hostinger => ('Exampletown, XX', 'VPS 2, billed monthly', 'Ubuntu 24.04 LTS'),
      };
      for (final option in [place, size, image, 'apps-main key']) {
        // Each choice made takes one "Choose" away, so the first one left is the next field.
        await tester.hit(find.text('Choose').first);
        await tester.hit(option);
      }
      expect(find.textContaining('a month'), findsWidgets);
      await tester.hit('Create server');
      expect(find.text('Create this server and pay for it?'), findsOneWidget);
      expect(await tester.askList(app, '/servers'), hasLength(2));
      await tester.hit('Create server');
      expect(await tester.askList(app, '/servers'), hasLength(3));
      expect(find.text('new-${p.name}-server'), findsWidgets);
    });
  }

  appTest(
    'advanced options fit a small screen and change the price',
    '/servers/new/hetzner',
    (tester, app) async {
      await tester.go(app, '/servers/new/hetzner');
      await tester.hit('Advanced options');
      await tester.hit('example');
      await tester.hit(find.text('Choose').at(0));
      await tester.hit('Exampletown, XX');
      await tester.hit(find.text('Choose').at(0));
      await tester.hit('Small');
      expect(find.text('€4.51 a month'), findsOneWidget);
      await tester.hit('Enable Hetzner backups');
      expect(find.text('€5.41 a month'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    size: _small,
    textScale: 2,
  );

  appTest('a size that is sold out in a place is not offered there', '/servers/new/hetzner', (tester, app) async {
    await tester.go(app, '/servers/new/hetzner');
    for (final (place, offered) in [('Exampletown, XX', false), ('Sampleville, YY', true)]) {
      await tester.hit(find.byWidgetPredicate((w) => w is AppSelect && w.label == 'Location'));
      await tester.hit(place);
      await tester.hit(find.byWidgetPredicate((w) => w is AppSelect && w.label == 'Server type'));
      expect(find.text('Large'), offered ? findsOneWidget : findsNothing, reason: place);
      await tester.hit(offered ? 'Large' : 'Small');
    }
  });

  test('a size without any place left is never offered', () {
    const gone = CloudSize('x', 'X', places: {}), anywhere = CloudSize('y', 'Y');
    expect((gone.isIn(null), gone.isIn('ex1')), (false, false));
    expect((anywhere.isIn(null), anywhere.isIn('ex1')), (true, true));
  });

  appTest(
    'a Hostinger token without access to keys and scripts still creates a server, and backups are named as extra',
    Routes.servers,
    (tester, app) async {
      await tester.runAsync(
        () => app
            .read(apiProvider)
            .post('/cloud-tokens', body: {'provider': 'hostinger', 'name': 'limited', 'token': 'FAKE'}),
      );
      await tester.go(app, '/servers/new/hostinger');
      await tester.hit(find.byWidgetPredicate((w) => w is AppSelect && w.label == 'Hostinger token'));
      await tester.hit('limited');
      await tester.hit('Advanced options');
      expect(find.textContaining('Could not be read with this token'), findsNWidgets(2));
      await tester.hit('Enable weekly Hostinger backups');
      for (final option in ['Exampletown, XX', 'VPS 2, billed monthly', 'Ubuntu 24.04 LTS', 'apps-main key']) {
        await tester.hit(find.text('Choose').first);
        await tester.hit(option);
      }
      expect(find.text('plus weekly backups, which cost extra'), findsOneWidget);
      await tester.hit('Create server');
      expect(find.textContaining('a month, plus weekly backups, which cost extra'), findsOneWidget);
      await tester.hit('Create server');
      expect(await tester.askList(app, '/servers'), hasLength(3));
    },
  );

  appTest('a saved script is filled in only after the phone lock', '/servers/new/hetzner', (tester, app) async {
    await tester.go(app, '/servers/new/hetzner');
    final lock = watchLock(app)..allow = false;
    await tester.hit('Advanced options');
    Future<String> pick() async {
      await tester.hit(find.byWidgetPredicate((w) => w is AppSelect && w.label == 'Saved cloud-init script'));
      await tester.hit('Basic setup');
      final field = find.byWidgetPredicate((w) => w is AppTextField && w.label == 'Cloud-init script');
      return tester.widget<AppTextField>(field).controller!.text;
    }

    expect(await pick(), isEmpty);
    lock.allow = true;
    expect(await pick(), isNotEmpty);
    expect(lock.asked, 2);
  });

  appTest('generates a private key and deletes an unused one', Routes.settings('private-keys'), (tester, app) async {
    await tester.hit(find.byTooltip('New private key'));
    await tester.hit('Generate a key');
    await tester.fill('Name *', 'phone key');
    await tester.hit('Generate');
    final keys = await tester.askList(app, '/security/keys');
    expect(keys.last['name'], 'phone key');
    expect('${keys.last['private_key']}', startsWith('-----BEGIN OPENSSH PRIVATE KEY-----'));
    expect(find.text('Public key'), findsOneWidget);
    await tester.hit('Delete private key');
    await tester.fill('phone key', 'phone key');
    await tester.hit('Delete');
    expect((await tester.askList(app, '/security/keys')).map((k) => k['name']), isNot(contains('phone key')));
  });

  appTest(
    'a key stays hidden until asked, and one in use is not deleted',
    '/more/private-keys/${'keymain'.padRight(24, '0')}',
    (tester, app) async {
      expect(find.textContaining('-----BEGIN'), findsNothing);
      await tester.hit(find.byTooltip('Show Private key'));
      expect(find.textContaining('-----BEGIN'), findsOneWidget);
      await tester.edit('General');
      await tester.fill('Name *', 'renamed key');
      await tester.hit('Save');
      expect(find.text('renamed key'), findsWidgets);
      await tester.hit('Delete private key');
      await tester.fill('renamed key', 'renamed key');
      await tester.hit('Delete');
      expect(find.text('Private Key is in use and cannot be deleted.'), findsOneWidget);
    },
  );

  appTest('cloud tokens are refused, added and validated', Routes.settings('cloud-tokens'), (tester, app) async {
    await tester.hit(find.byTooltip('New cloud token'));
    await tester.hit('Choose');
    await tester.hit('Vultr');
    await tester.fill('Name *', 'second account');
    await tester.fill('API token *', 'invalid');
    await tester.hit('Check and add');
    expect(find.textContaining('Invalid vultr token'), findsOneWidget);
    await tester.fill('API token *', 'FAKE');
    await tester.hit('Check and add');
    expect((await tester.askList(app, '/cloud-tokens')).map((t) => t['name']), contains('second account'));
    await tester.hit('Validate');
    expect(find.text('Token is valid.'), findsOneWidget);
  });

  appTest('cloud-init scripts are added and changed', Routes.settings('cloud-init'), (tester, app) async {
    await tester.hit('Basic setup');
    await tester.edit('Script');
    await tester.fill('Name *', 'Better setup');
    await tester.hit('Save');
    expect((await tester.askList(app, '/cloud-init-scripts')).single['name'], 'Better setup');
  });

  appTest('destinations are added, renamed and deleted', Routes.settings('destinations'), (tester, app) async {
    await tester.hit(find.byTooltip('New destination'));
    await tester.hit('Choose');
    await tester.hit('apps-main');
    await tester.fill('Docker network *', 'bridge');
    await tester.hit('Create');
    expect(find.textContaining('reserved by Docker'), findsWidgets);
    await tester.fill('Docker network *', 'second');
    await tester.hit('Create');
    final all = await tester.askList(app, '/destinations');
    expect(all, hasLength(3));
    await tester.hit('${all.last['name']}');
    await tester.hit('Delete destination');
    await tester.fill('${all.last['name']}', '${all.last['name']}');
    await tester.hit('Delete');
    expect(await tester.askList(app, '/destinations'), hasLength(2));
  });
}
