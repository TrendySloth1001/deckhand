import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/ssh/ssh_setup.dart';
import '../../../core/storage/prefs.dart';

/// Where an address is on the map, and whose network it is in. A guess from public lists, not a measurement.
@immutable
class Place {
  const Place({this.city, this.region, this.country, this.company});
  final String? city, region, country, company;

  String? get name {
    final parts = {?city, ?region, ?country};
    return parts.isEmpty ? null : parts.join(', ');
  }

  static Place? parse(Object? j) {
    if (j is! Json || j['success'] == false) return null;
    final net = j.object('connection');
    final p = Place(
      city: j.str('city'),
      region: j.str('region'),
      country: j.str('country'),
      company: net?.str('isp') ?? net?.str('org') ?? j.str('company'),
    );
    return p.name == null && p.company == null ? null : p;
  }

  Json toJson() => {'city': city, 'region': region, 'country': country, 'company': company};
}

/// Whether the whole internet can reach [a]. Any other address means nothing to an outside service.
bool isPublicAddress(InternetAddress a) {
  final b = a.rawAddress;
  if (a.isLoopback || a.isLinkLocal || a.isMulticast) return false;
  if (a.type == InternetAddressType.IPv6) return b[0] & 0xE0 == 0x20 && !(b[0] == 0x20 && b[1] == 1 && b[2] == 0x0D);
  return !(b[0] == 0 ||
      b[0] == 10 ||
      b[0] >= 240 ||
      b[0] == 172 && b[1] >= 16 && b[1] < 32 ||
      b[0] == 192 && b[1] == 168 ||
      b[0] == 100 && b[1] >= 64 && b[1] < 128);
}

const locationService = 'ipwho.is';

/// Asks the public service about a host. Separate so that tests stay off the internet.
final askPlaceProvider = Provider<Future<Place?> Function(String host)>((_) => _ask);

Future<Place?> _ask(String host) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final at = InternetAddress.tryParse(host) ?? (await InternetAddress.lookup(host)).firstOrNull;
    if (at == null) return null;
    if (!isPublicAddress(at)) throw const LocalAddress();
    final request = await client.getUrl(Uri.https(locationService, '/${at.address}'));
    request.headers.set(HttpHeaders.userAgentHeader, 'Deckhand');
    final answer = await request.close();
    final body = await utf8.decodeStream(answer);
    return answer.statusCode == 200 ? Place.parse(jsonDecode(body)) : null;
  } finally {
    client.close(force: true);
  }
}

class LocalAddress implements Exception {
  const LocalAddress();
  @override
  String toString() => 'This is an address in a private network, so there is no place to look up.';
}

/// What was found before. Nothing is looked up until someone asks for it.
final placeProvider = NotifierProvider.family<PlaceController, Place?, String>(PlaceController.new);

class PlaceController extends Notifier<Place?> {
  PlaceController(this.serverUuid);
  final String serverUuid;

  // Only for the host it was found for, whose address itself isn't kept here.
  String? _key(String? host) =>
      host == null ? null : 'place.${sha256.convert(utf8.encode('$serverUuid $host')).toString().substring(0, 24)}';

  @override
  Place? build() {
    final key = _key(ref.watch(sshSetupProvider(serverUuid).select((s) => s.value?.target.host)));
    final saved = key == null ? null : ref.watch(prefsProvider).getString(key);
    try {
      return saved == null ? null : Place.parse(jsonDecode(saved));
    } on FormatException {
      return null;
    }
  }

  Future<void> find() async {
    final host = (await ref.read(sshSetupProvider(serverUuid).future))?.target.host;
    if (host == null) return;
    final found = await ref.read(askPlaceProvider)(host).timeout(const Duration(seconds: 15));
    if (found == null) throw const _NotFound();
    await ref.read(prefsProvider).setString(_key(host)!, jsonEncode({...found.toJson()}));
    if (ref.mounted) state = found;
  }
}

class _NotFound implements Exception {
  const _NotFound();
  @override
  String toString() => 'The location could not be found. Try again later.';
}
