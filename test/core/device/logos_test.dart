import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:deckhand/core/device/logos.dart';
import 'package:flutter_test/flutter_test.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

void main() {
  late HttpServer site;
  late Uri home;
  final asked = <HttpRequest>[];
  late Map<String, void Function(HttpResponse r)> pages;

  setUp(() async {
    asked.clear();
    pages = {};
    site = await HttpServer.bind('127.0.0.1', 0);
    home = Uri.parse('http://127.0.0.1:${site.port}/');
    site.listen((r) {
      asked.add(r);
      final page = pages[r.uri.path];
      page == null ? r.response.statusCode = 404 : page(r.response);
      r.response.close();
    });
  });
  tearDown(() => site.close(force: true));

  void html(String path, String head) => pages[path] = (r) => r
    ..headers.contentType = ContentType.html
    ..write('<html><head>$head</head></html>');

  test('the icon for home screens comes first, after a redirect, and nothing private is sent', () async {
    pages['/'] = (r) => r
      ..statusCode = 302
      ..headers.set('location', '/login');
    html(
      '/login',
      '<link rel=icon href=/small.png sizes=32x32><link rel="apple-touch-icon" href="img/big.png?a=1&amp;b=2"/>',
    );
    pages['/img/big.png'] = (r) => r.add(_png);
    final logo = (await fetchLook(home)).logo;
    expect(logo!.fills, true);
    expect(logo.bytes, _png);
    expect(asked.last.uri.toString(), '/img/big.png?a=1&b=2');
    for (final r in asked) {
      expect(r.headers.value('authorization'), null);
      expect(r.headers.value('cookie'), null);
    }
  });

  test('a page in place of an icon is no logo, and the next one is tried', () async {
    html('/', '<link rel="icon" href="/gone.svg" type="image/svg+xml"><link rel="icon" href="/small.png">');
    html('/gone.svg', 'Not found');
    pages['/small.png'] = (r) => r.add(_png);
    expect((await fetchLook(home)).logo!.bytes, _png);
    html('/favicon.ico', '');
    html('/', '');
    expect((await fetchLook(home)).logo, null);
  });

  test('other websites are not asked', () async {
    expect(findIcons('<link rel="icon" href="https://elsewhere.example.com/i.png">', home), isEmpty);
    pages['/'] = (r) => r
      ..statusCode = 302
      ..headers.set('location', 'http://localhost:${site.port}/login');
    expect((await fetchLook(home)).logo, null);
    expect(asked.where((r) => r.uri.path == '/login'), isEmpty);
  });

  test('a picture that unpacks into something huge is refused', () async {
    final huge = [..._png]..setRange(16, 24, [0, 1, 0, 0, 0, 1, 0, 0]);
    pages['/x.png'] = (r) => r.add(huge);
    expect(await fetchPicture(home.resolve('/x.png')), null);
  });

  test('names of websites and products', () {
    expect(siteHost('https://Shop.example.com:3000/api'), 'shop.example.com');
    expect(siteHost('shop.example.com'), 'shop.example.com');
    expect(siteHost(''), null);
    expect(
      [ownsSite('shop.example.com'), ownsSite('https://shop.example.com/'), ownsSite('shop.example.com/api')],
      [true, true, false],
    );
    expect(brandOf('postgres:16-alpine'), 'postgresql');
    expect(brandOf('pgvector/pgvector:pg17'), 'postgresql');
    expect(brandOf('ghcr.io/valkey-io/valkey@sha256:ab'), 'valkey');
    expect(brandOf('traefik:v3'), 'traefik');
    expect(brandOf('registry.example.com/acme/shop:1'), null);
    expect(brandOf(null), null);
  });

  test('what a website is made with comes from its traces, also when it answers with an error', () async {
    expect(techOf({'x-powered-by': 'Next.js'}, ''), 'nextjs');
    expect(techOf({}, '<script src="/_next/static/a.js">'), 'nextjs');
    expect(techOf({'x-powered-by': 'PHP/8.3', 'set-cookie': 'laravel_session=x'}, ''), 'laravel');
    expect(techOf({'x-powered-by': 'PHP/8.3'}, ''), 'php');
    expect(techOf({'server': 'uvicorn'}, ''), 'fastapi');
    expect(techOf({'server': 'nginx', 'x-dns-prefetch-control': 'off'}, '<html>node next php</html>'), null);
    pages['/'] = (r) => r
      ..statusCode = 404
      ..headers.set('x-powered-by', 'Express');
    final look = await fetchLook(home);
    expect((look.logo, look.tech), (null, 'nodejs'));
  });

  test('a look survives being saved', () {
    for (final (logo, tech) in [
      (Logo(_png, fills: true), 'nextjs'),
      (Logo(_png, fills: false), null),
      (null, 'php'),
      (null, null),
    ]) {
      final back = unpackLook(Uint8List.fromList(packLook(SiteLook(logo: logo, tech: tech))));
      expect(back.logo?.bytes, logo?.bytes);
      expect((back.logo?.fills, back.tech), (logo?.fills, tech));
    }
  });
}
