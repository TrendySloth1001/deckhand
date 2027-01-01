import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'logo_check.dart';
import 'phone_channel.dart';

export 'logo_check.dart' show plainSvg;

/// The icon of a website.
class Logo {
  Logo(this.bytes, {required this.fills, this.pale = false});
  final Uint8List bytes;

  /// Made to fill a tile, as icons for a phone's home screen are. Others get some room around them.
  final bool fills;

  /// Drawn in white or nearly, for a dark page.
  final bool pale;

  late final bool isSvg = _kind(bytes) == 'svg';
}

/// What a website says about itself.
@immutable
class SiteLook {
  const SiteLook({this.logo, this.tech, this.isPage = false});
  final Logo? logo;

  /// What it is made with, by the name of its picture in assets/tech, such as `nextjs`.
  final String? tech;

  /// Answers with a page for people, and not with data.
  final bool isPage;
}

/// The look of the website at a host name, or at the address of a picture. Kept on the phone for a week.
final siteLookProvider = FutureProvider.family<SiteLook, String>((ref, host) {
  if (debugLogos case final given?) {
    return SiteLook(
      logo: given[host] ?? given[host.split('/').last.split('.').first],
      tech: debugTech[host],
      isPage: debugTech.containsKey(host),
    );
  }
  // Tests and a computer don't go looking on the internet.
  return hasPhoneChannel ? _queue.run(() => _stored(host)) : const SiteLook();
});

/// Where a Coolify keeps the logos of the databases and services it knows. Also works as a key for [siteLookProvider].
List<String> brandAddresses(String baseUrl, String brand) => [
  for (final ending in const ['svg', 'png', 'webp']) '$baseUrl/svgs/${Uri.encodeComponent(brand)}.$ending',
];

/// The name Coolify files a Docker image's logo under, or null for an image that is someone's own.
String? brandOf(String? image) {
  if (image == null) return null;
  final name = image.toLowerCase().split('@').first.split('/').last.split(':').first;
  for (final (part, brand) in const [
    ('postg', 'postgresql'),
    ('pgvector', 'postgresql'),
    ('redis', 'redis'),
    ('valkey', 'valkey'),
    ('mysql', 'mysql'),
    ('mariadb', 'mariadb'),
    ('mongo', 'mongodb'),
    ('keydb', 'keydb'),
    ('dragonfly', 'dragonfly'),
    ('clickhouse', 'clickhouse'),
  ]) {
    if (name.contains(part)) return brand;
  }
  // Official images have no owner in front of their name.
  final official = !image.contains('/') && !image.startsWith('sha256');
  return official && RegExp(r'^[a-z][a-z0-9-]{1,30}$').hasMatch(name) ? name : null;
}

@visibleForTesting
Map<String, Logo>? debugLogos;

@visibleForTesting
Map<String, String> debugTech = {};

/// The host in an address of Coolify, which may leave out the scheme and have a port and a path.
String? siteHost(String? domain) {
  if (domain == null || domain.isEmpty) return null;
  final u = Uri.tryParse(domain.contains('://') ? domain : 'https://$domain');
  return u == null || u.host.isEmpty ? null : u.host.toLowerCase();
}

/// False for an app that only has a path of its website, like an API under `/api`. What the rest of the site is made
/// with says nothing about it.
bool ownsSite(String? domain) {
  final u = domain == null ? null : Uri.tryParse(domain.contains('://') ? domain : 'https://$domain');
  return u != null && (u.path.isEmpty || u.path == '/');
}

/// Forgets every logo, so that nothing tells which websites were here.
Future<void> clearLogos() async {
  try {
    final folder = await _folder();
    if (await folder.exists()) await folder.delete(recursive: true);
  } catch (_) {
    // Only icons of public websites.
  }
}

Future<Directory> _folder() async => Directory('${(await getApplicationCacheDirectory()).path}/logos');

Future<SiteLook> _stored(String host) async {
  File? file;
  try {
    file = File('${(await _folder()).path}/4-${sha256.convert(utf8.encode(host))}');
    final about = await file.stat();
    if (about.type == FileSystemEntityType.file) {
      final saved = unpackLook(await file.readAsBytes());
      // Without a logo it is tried again sooner, because the site may have been down.
      final keep = saved.logo == null ? const Duration(hours: 12) : const Duration(days: 7);
      if (DateTime.now().difference(about.modified) < keep) return saved;
    }
  } catch (_) {
    // Read from the website below.
  }
  final look = host.contains('://')
      ? SiteLook(logo: await fetchPicture(Uri.parse(host), check: checkLogo))
      : await fetchLook(Uri.https(host, '/'), check: checkLogo);
  try {
    await file?.parent.create(recursive: true);
    await file?.writeAsBytes(packLook(look));
  } catch (_) {
    // Asked for again next time.
  }
  return look;
}

/// As a file: whether the logo fills its tile (1) and is pale (2) and there is a page (4), the length of the technology's name, that name, and the logo.
@visibleForTesting
List<int> packLook(SiteLook look) {
  final tech = ascii.encode(look.tech ?? '');
  final logo = look.logo;
  return [
    (logo?.fills ?? false ? 1 : 0) + (logo?.pale ?? false ? 2 : 0) + (look.isPage ? 4 : 0),
    tech.length,
    ...tech,
    ...?look.logo?.bytes,
  ];
}

@visibleForTesting
SiteLook unpackLook(Uint8List b) {
  final end = 2 + b[1];
  return SiteLook(
    isPage: b.first & 4 == 4,
    tech: end == 2 ? null : ascii.decode(b.sublist(2, end)),
    logo: b.length == end ? null : Logo(b.sublist(end), fills: b.first & 1 == 1, pale: b.first & 2 == 2),
  );
}

/// Reads [page], what it is made with, and its best icon, all from that one website. Sends nothing but the plain
/// requests: no token and no cookies.
/// An icon that [check] gives null for is passed over.
Future<SiteLook> fetchLook(Uri page, {LogoCheck? check}) async =>
    await _with((client) => _fetch(client, page, check)) ?? const SiteLook();

typedef LogoCheck = Future<Logo?> Function(Logo logo);

/// Reads the picture at [at] itself.
Future<Logo?> fetchPicture(Uri at, {LogoCheck? check}) => _with((client) async {
  final got = await _get(client, at, max: 400 * 1024);
  if (got == null || !_usable(got.$2)) return null;
  final logo = Logo(plainSvg(got.$2), fills: false);
  return check == null ? logo : await check(logo);
});

Future<T?> _with<T>(Future<T?> Function(HttpClient client) read) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    return await read(client).timeout(const Duration(seconds: 20));
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

Future<SiteLook> _fetch(HttpClient client, Uri page, LogoCheck? check) async {
  final icons = <({Uri at, bool fills})>[];
  final said = <String, String>{};
  String? tech;
  var isPage = false;
  if (await _get(client, page, max: 800 * 1024, cut: true, said: said) case (final at, final body)?) {
    final html = utf8.decode(body, allowMalformed: true);
    icons.addAll(findIcons(html, at));
    isPage = (said['content-type'] ?? '').contains('text/html');
    tech = techOf(said, html);
  } else {
    tech = techOf(said, '');
  }
  // An address that answers with data, or not at all, has no icon either.
  icons.add((at: page.resolve('/favicon.ico'), fills: false));
  for (final icon in icons.take(5)) {
    final got = await _get(client, icon.at, max: 400 * 1024);
    if (got == null || !_usable(got.$2)) continue;
    final found = Logo(plainSvg(got.$2), fills: icon.fills);
    final logo = check == null ? found : await check(found);
    if (logo != null) return SiteLook(logo: logo, tech: tech, isPage: isPage);
  }
  return SiteLook(tech: tech, isPage: isPage);
}

/// What a website is made with, from the traces that frameworks leave. Null when there are none: it is never guessed.
@visibleForTesting
String? techOf(Map<String, String> headers, String html) {
  final by = (headers['x-powered-by'] ?? '').toLowerCase(), server = (headers['server'] ?? '').toLowerCase();
  final cookies = headers['set-cookie'] ?? '';
  final traces = <(String, bool)>[
    ('nextjs', by.contains('next.js') || headers.keys.any((k) => k.startsWith('x-nextjs')) || html.contains('/_next/')),
    ('nuxtjs', by.contains('nuxt') || html.contains('/_nuxt/')),
    ('astro', html.contains('/_astro/')),
    ('svelte', html.contains('/_app/immutable/')),
    ('angular', html.contains(' ng-version="')),
    ('wordpress', html.contains('/wp-content/') || html.contains('/wp-includes/')),
    ('laravel', cookies.contains('laravel_session')),
    ('php', by.startsWith('php') || cookies.contains('PHPSESSID')),
    ('django', cookies.contains('csrftoken=') || html.contains('csrfmiddlewaretoken')),
    ('fastapi', server.contains('uvicorn')),
    ('flask', server.contains('werkzeug')),
    ('python', server.contains('gunicorn')),
    ('dotnetcore', server.contains('kestrel') || by.contains('asp.net')),
    // Express, and Helmet, which Express and its relatives use and which sets this pair.
    ('nodejs', by.contains('express') || cookies.contains('connect.sid')),
    ('nodejs', headers['x-dns-prefetch-control'] == 'off' && headers.containsKey('x-permitted-cross-domain-policies')),
  ];
  for (final (name, found) in traces) {
    if (found) return name;
  }
  return null;
}

/// The icons a page names, best first: the one for home screens, drawings, then the largest picture.
@visibleForTesting
List<({Uri at, bool fills})> findIcons(String html, Uri page) {
  final found = <({Uri at, bool fills, int rank})>[];
  for (final tag in RegExp('<link\\b[^>]*>', caseSensitive: false).allMatches(html)) {
    final parts = {
      for (final m in RegExp(
        '([a-z-]+)\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\'|([^\\s>]+))',
        caseSensitive: false,
      ).allMatches(tag[0]!))
        m[1]!.toLowerCase(): m[2] ?? m[3] ?? m[4] ?? '',
    };
    final rel = (parts['rel'] ?? '').toLowerCase().split(RegExp(r'\s+'));
    final href = parts['href']?.replaceAll('&amp;', '&');
    final apple = rel.any((r) => r.startsWith('apple-touch-icon'));
    if (href == null || !(apple || rel.contains('icon'))) continue;
    final Uri at;
    try {
      at = page.resolve(href);
    } on FormatException catch (_) {
      continue;
    }
    if (!_sameSite(at, page)) continue;
    final svg = parts['type'] == 'image/svg+xml' || at.path.endsWith('.svg');
    final size = int.tryParse(RegExp(r'^\d+').stringMatch(parts['sizes'] ?? '') ?? '') ?? 0;
    found.add((
      at: at,
      fills: apple,
      rank: apple
          ? 1000000
          : svg
          ? 100000
          : size,
    ));
  }
  found.sort((a, b) => b.rank.compareTo(a.rank));
  return [for (final f in found) (at: f.at, fills: f.fills)];
}

/// An app's page can name any address. Only its own website is asked.
bool _sameSite(Uri a, Uri b) {
  String bare(Uri u) => u.host.replaceFirst('www.', '');
  return a.scheme == b.scheme && bare(a) == bare(b) && a.port == b.port;
}

/// The final address and what is there. [said] gets the headers, also of an answer that is an error. With [cut], a longer answer is used up to [max]; otherwise it is refused.
Future<(Uri, Uint8List)?> _get(
  HttpClient client,
  Uri start, {
  required int max,
  bool cut = false,
  Map<String, String>? said,
}) async {
  var at = start;
  for (var hop = 0; hop < 4; hop++) {
    final request = await client.getUrl(at);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.userAgentHeader, 'Deckhand');
    final answer = await request.close();
    answer.headers.forEach((name, values) => said?[name] = values.join('\n'));
    if (answer.isRedirect) {
      final to = answer.headers.value(HttpHeaders.locationHeader);
      await answer.drain<void>();
      if (to == null) return null;
      final next = at.resolve(to);
      if (!_sameSite(next, start)) return null;
      at = next;
      continue;
    }
    if (answer.statusCode != 200) {
      await answer.drain<void>();
      return null;
    }
    final body = BytesBuilder(copy: false);
    await for (final part in answer) {
      body.add(part);
      if (body.length > max) {
        if (!cut) return null;
        break;
      }
    }
    return (at, body.takeBytes());
  }
  return null;
}

/// Judged by the content, because many websites answer with a page where there is no icon.
String? _kind(Uint8List b) {
  bool starts(List<int> with_) => b.length > with_.length && listEquals(b.sublist(0, with_.length), with_);
  if (starts(const [0x89, 0x50, 0x4E, 0x47])) return 'png';
  if (starts(const [0xFF, 0xD8, 0xFF])) return 'jpg';
  if (starts(const [0, 0, 1, 0])) return 'ico';
  if (b.length > 12 && ascii.decode(b.sublist(8, 12), allowInvalid: true) == 'WEBP') return 'webp';
  final text = utf8.decode(b.take(1000).toList(), allowMalformed: true).trimLeft();
  return text.startsWith('<') && text.contains('<svg') && !text.toLowerCase().contains('<html') ? 'svg' : null;
}

bool _usable(Uint8List b) {
  final kind = _kind(b);
  if (kind != 'png' || b.length < 24) return kind != null;
  // A small file can unpack into an enormous picture.
  final size = ByteData.sublistView(b, 16, 24);
  return size.getUint32(0) <= 2048 && size.getUint32(4) <= 2048;
}

final _queue = _Queue(4);

/// Runs only so many at once.
class _Queue {
  _Queue(this._free);
  int _free;
  final _waiting = <Completer<void>>[];

  Future<T> run<T>(Future<T> Function() work) async {
    if (_free > 0) {
      _free--;
    } else {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    }
    try {
      return await work();
    } finally {
      _waiting.isEmpty ? _free++ : _waiting.removeAt(0).complete();
    }
  }
}
