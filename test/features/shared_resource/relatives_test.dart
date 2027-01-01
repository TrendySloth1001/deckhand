import 'dart:io';

import 'package:deckhand/features/shared_resource/shared_resource.dart';
import 'package:deckhand/ui/ui.dart';
import 'package:flutter_test/flutter_test.dart';

ResourceItem app(String name, {String? repo, String? domain, int environment = 1, String pack = 'dockerfile'}) =>
    ResourceItem.fromJson({
      'uuid': name,
      'name': name,
      'git_repository': repo,
      'fqdn': domain,
      'environment_id': environment,
      'build_pack': pack,
    }, 'application');

void main() {
  test('apps of one repository, or with one first word in an environment, belong together', () {
    final all = withRelatives([
      app('api', repo: 'git@git.example.com:acme/shop.git'),
      app('site', repo: 'acme/shop', domain: 'https://shop.example.com', environment: 2),
      app('blog-web', domain: 'https://blog.example.com'),
      app('blog-worker'),
      app('blog-worker', environment: 3),
      // Images all get the same repository from Coolify, which means nothing.
      app('one', repo: 'coollabsio/coolify', domain: 'https://one.example.com', pack: 'dockerimage'),
      app('two', repo: 'coollabsio/coolify', pack: 'dockerimage'),
    ]);
    expect(
      [for (final r in all) r.relatives],
      [
        ['shop.example.com'],
        <String>[],
        <String>[],
        ['blog.example.com'],
        <String>[],
        <String>[],
        <String>[],
      ],
    );
  });

  test('a compose app is found by the domain of a part', () {
    final r = ResourceItem.fromJson({
      'name': 'x',
      'docker_compose_domains': r'{"api":{"domain":""},"web":{"domain":"https:\/\/pay.example.com"}}',
    }, 'application');
    expect(r.domain, 'pay.example.com');
  });

  test('every technology has its picture', () {
    for (final t in techNames.keys) {
      expect(File('assets/tech/$t.svg').existsSync(), true, reason: t);
    }
  });
}
