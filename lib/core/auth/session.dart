import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/json.dart';
import '../device/logos.dart';
import '../device/site_view.dart';
import '../device/temp_files.dart';
import '../ssh/old_keys.dart';
import '../ssh/phone_key.dart';
import '../ssh/ssh_setup.dart';
import '../../features/ask/ask_storage.dart';
import '../storage/prefs.dart';
import '../storage/secure_store.dart';

/// One Coolify this phone is signed in to.
@immutable
class Connection {
  const Connection({required this.id, required this.name, required this.baseUrl, required this.token, this.teamId, this.teamName, this.version});

  factory Connection.fromJson(Json j) => Connection(
        id: j['id'] as String,
        name: j['name'] as String,
        baseUrl: j['baseUrl'] as String,
        token: j['token'] as String,
        teamId: j['teamId'] as int?,
        teamName: j['teamName'] as String?,
        version: j['version'] as String?,
      );

  final String id;
  final String name;

  /// Scheme, host and port only, for example https://coolify.example.com
  final String baseUrl;
  final String token;

  /// Names can be used twice on one Coolify. Null for a connection saved before this was kept.
  final int? teamId;
  final String? teamName;
  final String? version;

  String get host => Uri.parse(baseUrl).host;

  bool isTeam(int? id, String? name) => teamId != null && id != null ? teamId == id : teamName == name;

  Connection copyWith({String? name, String? token, int? teamId, String? teamName, String? version}) => Connection(
        id: id,
        name: name ?? this.name,
        baseUrl: baseUrl,
        token: token ?? this.token,
        teamId: teamId ?? this.teamId,
        teamName: teamName ?? this.teamName,
        version: version ?? this.version,
      );

  Json toJson() => {'id': id, 'name': name, 'baseUrl': baseUrl, 'token': token, 'teamId': teamId, 'teamName': teamName, 'version': version};

  /// Leaves the token out, so a stray log line can't leak it.
  @override
  String toString() => 'Connection($name, $baseUrl)';
}

@immutable
class Session {
  const Session({this.connections = const [], this.activeId});
  final List<Connection> connections;
  final String? activeId;

  Connection? get active {
    for (final c in connections) {
      if (c.id == activeId) return c;
    }
    return connections.isEmpty ? null : connections.first;
  }
}

/// Turns what someone typed into an address, or explains what is wrong with it.
/// Plain http is refused in release builds, because the token would travel unprotected.
String normaliseAddress(String input, {bool allowHttp = kDebugMode}) {
  var s = input.trim();
  if (s.isEmpty) throw const FormatException('Enter the address of your Coolify.');
  if (!s.contains('://')) s = 'https://$s';
  final u = Uri.tryParse(s);
  if (u == null || u.host.isEmpty || u.userInfo.isNotEmpty || u.host.contains(' ')) {
    throw const FormatException("That doesn't look like a web address.");
  }
  if (u.scheme != 'https' && !(allowHttp && u.scheme == 'http')) {
    throw const FormatException('Use an https address, so your token is protected on the way.');
  }
  return Uri(scheme: u.scheme, host: u.host, port: u.hasPort ? u.port : null).toString();
}

final sessionProvider = AsyncNotifierProvider<SessionController, Session>(SessionController.new);

class SessionController extends AsyncNotifier<Session> {
  static const _key = 'connections.v1';
  SecureStore get _store => ref.read(secureStoreProvider);

  @override
  Future<Session> build() => _read();

  /// Throws when the phone's storage can't be read, which can pass.
  Future<Session> _read() async {
    final raw = await _store.read(_key);
    if (raw == null) return const Session();
    try {
      final j = jsonDecode(raw) as Json;
      return Session(
        connections: [for (final c in j['connections'] as List) Connection.fromJson(Map<String, dynamic>.from(c as Map))],
        activeId: j['activeId'] as String?,
      );
    } catch (_) {
      // Unreadable storage means signing in again, never a crash at start.
      return const Session();
    }
  }

  /// The saved connections. Reads them again if that failed at the start, because saving replaces all of them.
  Future<Session> _kept() async {
    if (state.value case final s?) return s;
    try {
      return await _read();
    } catch (_) {
      throw const ApiException(ApiErrorKind.other, "The connections saved on this phone can't be read, so nothing was changed. Try again.");
    }
  }

  /// Gives up on storage that stays unreadable. Every token and key on this phone is gone after this.
  Future<void> startAgain() async {
    await _store.deleteAll('');
    ref
      ..invalidate(phoneKeysProvider)
      ..invalidate(oldKeysProvider)
      ..invalidateSelf();
  }

  Future<void> _save(Session s) async {
    await _store.write(_key, jsonEncode({'connections': [for (final c in s.connections) c.toJson()], 'activeId': s.activeId}));
    state = AsyncData(s);
  }

  /// Checks the address and token with the server, and only then keeps them.
  Future<void> signIn({required String address, required String token, String? name}) async {
    final baseUrl = normaliseAddress(address);
    final t = token.trim();
    final (teamId, team, version) = await _check(baseUrl, t);
    final s = await _kept();
    final same = s.connections.where((c) => c.baseUrl == baseUrl && c.isTeam(teamId, team)).firstOrNull;
    final given = name?.trim() ?? '';
    final c = Connection(
      id: same?.id ?? List.generate(16, (_) => Random.secure().nextInt(16).toRadixString(16)).join(),
      name: given.isNotEmpty ? given : same?.name ?? Uri.parse(baseUrl).host,
      baseUrl: baseUrl,
      token: t,
      teamId: teamId,
      teamName: team,
      version: version,
    );
    await _save(Session(connections: [for (final o in s.connections) if (o.id != c.id) o, c], activeId: c.id));
  }

  Future<(int?, String?, String?)> _check(String baseUrl, String token) async {
    final api = ApiClient(baseUrl: baseUrl, token: token);
    try {
      final team = await api.getObject('/teams/current');
      String? version;
      try {
        version = (await api.get('/version'))?.toString().trim();
      } on ApiException {
        version = null;
      }
      return (team.integer('id'), team.str('name'), version);
    } on ApiException catch (e) {
      throw switch (e.kind) {
        ApiErrorKind.unauthenticated => const ApiException(ApiErrorKind.unauthenticated, "Coolify didn't accept this token. Copy it again, including the number and | at the start."),
        ApiErrorKind.notFound => const ApiException(ApiErrorKind.notFound, "There is no Coolify at this address, or its API is turned off."),
        _ => e,
      };
    } finally {
      api.close();
    }
  }

  Future<void> replaceToken(String id, String token) async {
    final s = state.requireValue;
    final c = s.connections.firstWhere((c) => c.id == id);
    final (teamId, team, version) = await _check(c.baseUrl, token.trim());
    if (!c.isTeam(teamId, team)) {
      // Keeping the name would make it look like the same servers.
      throw ApiException(
        ApiErrorKind.validation,
        'This token belongs to another team${team == null ? '' : ', $team'}. Nothing was changed. To use it, add it as a new connection.',
      );
    }
    final next = c.copyWith(token: token.trim(), teamId: teamId, teamName: team, version: version);
    await _save(Session(connections: [for (final o in s.connections) o.id == id ? next : o], activeId: s.activeId));
  }

  Future<void> rename(String id, String name) async {
    final s = state.requireValue;
    await _save(Session(connections: [for (final o in s.connections) o.id == id ? o.copyWith(name: name.trim()) : o], activeId: s.activeId));
  }

  Future<void> switchTo(String id) async => _save(Session(connections: state.requireValue.connections, activeId: id));

  /// Forgets a connection on this phone. The token stays valid until it is revoked in Coolify.
  /// Another connection that is in use stays in use.
  Future<void> signOut(String id) async {
    final s = state.requireValue;
    final left = [for (final c in s.connections) if (c.id != id) c];
    // The servers go on allowing this phone's key, so where they are is kept until the key is taken off.
    await ref.read(oldKeysProvider.notifier).beforeSignOut(id);
    await _save(Session(connections: left, activeId: s.active?.id == id ? left.firstOrNull?.id : s.active?.id));
    // Addresses and fingerprints saved for its servers go too.
    await _store.deleteAll('${SshSetupController.storagePrefix}$id.');
    await ref.read(prefsProvider).remove('favourites.$id');
    await ref.read(prefsProvider).remove(AskStorage.leftOut(id));
    await ref.read(prefsProvider).remove(AskStorage.powers(id));
    await _store.delete(AskStorage.history(id));
    await _store.delete(AskStorage.log(id));
    // Nothing needs the key any more, and without its private half it opens nothing.
    if (left.isEmpty) {
      await ref.read(phoneKeysProvider).forget();
      await _store.delete(AskStorage.key);
      ref.invalidate(phoneKeysProvider);
    }
    unawaited(clearLogos());
    unawaited(clearSiteViews());
    unawaited(wipeTempFiles());
  }
}
