import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'phone_channel.dart';

/// The icon of a website.
class Logo {
  Logo(this.bytes, {required this.fills});
  final Uint8List bytes;

  /// Made to fill a tile, as icons for a phone's home screen are. Others get some room around them.
  final bool fills;

  late final bool isSvg = _kind(bytes) == 'svg';
}

/// The logo of the website at a host name, or null when it has none. Kept on the phone for a week.
final logoProvider = FutureProvider.family<Logo?, String>((ref, host) {
  if (debugLogos case final given?) return given[host] ?? given[host.split('/').last.split('.').first];
  // Tests and a computer don't go looking on the internet.
  return hasPhoneChannel ? _queue.run(() => _stored(host)) : null;
});

/// Where a Coolify keeps the logos of the databases and services it knows. Also works as a key for [logoProvider].
List<String> brandAddresses(String baseUrl, String brand) => [
  for (final ending in const ['svg', 'png']) '$baseUrl/svgs/${Uri.encodeComponent(brand)}.$ending',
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

/// The host in an address of Coolify, which may leave out the scheme and have a port and a path.
String? siteHost(String? domain) {
  if (domain == null || domain.isEmpty) return null;
  final u = Uri.tryParse(domain.contains('://') ? domain : 'https://$domain');
  return u == null || u.host.isEmpty ? null : u.host.toLowerCase();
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

Future<Logo?> _stored(String host) async {
  File? file;
  try {
    file = File('${(await _folder()).path}/${sha256.convert(utf8.encode(host))}');
    final about = await file.stat();
    if (about.type == FileSystemEntityType.file) {
      final saved = await file.readAsBytes();
      // Nothing was found last time. It is tried again sooner, because the site may have been down.
      final keep = saved.isEmpty ? const Duration(hours: 12) : const Duration(days: 7);
      if (DateTime.now().difference(about.modified) < keep) {
        return saved.isEmpty ? null : Logo(saved.sublist(1), fills: saved.first == 1);
      }
    }
  } catch (_) {
    // Read from the website below.
  }
  final logo = host.contains('://') ? await fetchPicture(Uri.parse(host)) : await fetchLogo(Uri.https(host, '/'));
  try {
    await file?.parent.create(recursive: true);
    await file?.writeAsBytes(logo == null ? const [] : [logo.fills ? 1 : 0, ...logo.bytes]);
  } catch (_) {
    // Asked for again next time.
  }
  return logo;
}

/// Reads [page] and then its best icon, all from that one website. Sends nothing but the plain requests:
/// no token and no cookies.
Future<Logo?> fetchLogo(Uri page) => _with((client) => _fetch(client, page));

/// Reads the picture at [at] itself.
Future<Logo?> fetchPicture(Uri at) => _with((client) async {
  final got = await _get(client, at, max: 400 * 1024);
  return got != null && _usable(got.$2) ? Logo(got.$2, fills: false) : null;
});

Future<Logo?> _with(Future<Logo?> Function(HttpClient client) read) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    return await read(client).timeout(const Duration(seconds: 20));
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

Future<Logo?> _fetch(HttpClient client, Uri page) async {
  final icons = <({Uri at, bool fills})>[];
  if (await _get(client, page, max: 800 * 1024, cut: true) case (final at, final body)?) {
    icons.addAll(findIcons(utf8.decode(body, allowMalformed: true), at));
  }
  icons.add((at: page.resolve('/favicon.ico'), fills: false));
  for (final icon in icons.take(5)) {
    final got = await _get(client, icon.at, max: 400 * 1024);
    if (got != null && _usable(got.$2)) return Logo(got.$2, fills: icon.fills);
  }
  return null;
}

/// The icons a page names, best first: the one for home screens, drawings, then the largest picture.
@visibleForTesting
List<({Uri at, bool fills})> findIcons(String html, Uri page) {
  final found = <({Uri at, bool fills, int rank})>[];
  for (final tag in RegExp('<link\\b[^>]*>', caseSensitive: false).allMatches(html)) {
    final parts = {
      for (final m in RegExp('([a-z-]+)\\s*=\\s*(?:"([^"]*)"|\'([^\']*)\'|([^\\s>]+))', caseSensitive: false).allMatches(tag[0]!))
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
    found.add((at: at, fills: apple, rank: apple ? 1000000 : svg ? 100000 : size));
  }
  found.sort((a, b) => b.rank.compareTo(a.rank));
  return [for (final f in found) (at: f.at, fills: f.fills)];
}

/// An app's page can name any address. Only its own website is asked.
bool _sameSite(Uri a, Uri b) {
  String bare(Uri u) => u.host.replaceFirst('www.', '');
  return a.scheme == b.scheme && bare(a) == bare(b) && a.port == b.port;
}

/// The final address and what is there. With [cut], a longer answer is used up to [max]; otherwise it is refused.
Future<(Uri, Uint8List)?> _get(HttpClient client, Uri start, {required int max, bool cut = false}) async {
  var at = start;
  for (var hop = 0; hop < 4; hop++) {
    final request = await client.getUrl(at);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.userAgentHeader, 'Deckhand');
    final answer = await request.close();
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
