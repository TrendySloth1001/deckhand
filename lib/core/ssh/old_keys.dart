import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/json.dart';
import '../storage/secure_store.dart';
import 'phone_key.dart';
import 'ssh_pool.dart';
import 'ssh_setup.dart';

/// A key of this phone that servers may still allow, although the app doesn't use it there any more.
@immutable
class OldKey {
  const OldKey(this.publicKey, this.places);
  final String publicKey;

  /// Such as root@server.example.com
  final List<String> places;
}

final oldKeysProvider = AsyncNotifierProvider<OldKeys, List<OldKey>>(OldKeys.new);

/// Keeps what someone needs to take this phone's key off a server, after signing out or making a new key.
/// Only public keys and addresses are kept here, until the person says that it is done.
class OldKeys extends AsyncNotifier<List<OldKey>> {
  static const storageKey = 'ssh.old-keys.v1';
  SecureStore get _store => ref.read(secureStoreProvider);
  PhoneKeys get _keys => ref.read(phoneKeysProvider);

  @override
  Future<List<OldKey>> build() async {
    final raw = await _store.read(storageKey);
    if (raw == null) return const [];
    try {
      return [
        for (final j in jsonList(jsonDecode(raw)))
          OldKey(j['key'] as String, [for (final p in j['places'] as List) '$p']),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _save(List<OldKey> next) async {
    next = [
      for (final k in next)
        if (k.places.isNotEmpty) k,
    ];
    await _store.write(
      storageKey,
      jsonEncode([
        for (final k in next) {'key': k.publicKey, 'places': k.places},
      ]),
    );
    state = AsyncData(next);
  }

  /// Where the phone's key was set up, for the connection with this id, or for all of them.
  Future<List<String>> placesOf([String? connectionId]) async => {
    for (final s in (await _setups(connectionId)).values)
      if (s.hostKey != null) s.place,
  }.toList()..sort();

  Future<Map<String, SshSetup>> _setups([String? connectionId]) async => {
    for (final MapEntry(:key, :value) in (await _store.readAll(
      '${SshSetupController.storagePrefix}${connectionId == null ? '' : '$connectionId.'}',
    )).entries)
      key: ?SshSetup.decode(key.split('.').last, value),
  };

  Future<void> _remember(List<String> places) async {
    final key = await _keys.load();
    if (key == null || places.isEmpty) return;
    final all = await future;
    final before = [
      for (final k in all)
        if (k.publicKey == key.publicKey) ...k.places,
    ];
    await _save([
      for (final k in all)
        if (k.publicKey != key.publicKey) k,
      OldKey(key.publicKey, ({...before, ...places}.toList()..sort())),
    ]);
  }

  /// Call before signing out, while the addresses are still there.
  Future<void> beforeSignOut(String connectionId) async => _remember(await placesOf(connectionId));

  /// Gives the phone a new key. Every server has to allow it before SSH works there again.
  Future<void> replace() async {
    final setups = await _setups();
    await _remember(await placesOf());
    await _keys.replace();
    for (final MapEntry(:key, value: s) in setups.entries) {
      await _store.write(key, SshSetup(target: s.target, hostKey: s.hostKey, trustedAt: s.trustedAt).encode());
    }
    ref
      ..invalidate(phoneKeysProvider)
      ..invalidate(sshSetupProvider);
    // What is still open was let in with the old key.
    for (final server in {for (final s in setups.values) s.target.serverUuid}) {
      if (ref.exists(sshConnectionProvider(server))) ref.read(sshConnectionProvider(server)).reset();
    }
  }

  /// The key is gone from this place, or is in use there again.
  Future<void> drop(String publicKey, String place) async {
    final all = await future;
    if (!all.any((k) => k.publicKey == publicKey && k.places.contains(place))) return;
    await _save([
      for (final k in all)
        k.publicKey == publicKey
            ? OldKey(publicKey, [
                for (final p in k.places)
                  if (p != place) p,
              ])
            : k,
    ]);
  }

  /// The person has taken them all off.
  Future<void> clear() async {
    await _store.delete(storageKey);
    state = const AsyncData([]);
  }
}
