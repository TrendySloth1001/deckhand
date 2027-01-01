import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/secure_store.dart';

/// This phone's own SSH key. The private half can only be used to sign: nothing here hands it out.
class PhoneKey {
  PhoneKey._(this._pair);

  static Future<PhoneKey> _fromSeed(List<int> seed) async {
    final public = (await (await Ed25519().newKeyPairFromSeed(seed)).extractPublicKey()).bytes;
    // OpenSSH keeps the public half behind the seed.
    return PhoneKey._(
      OpenSSHEd25519KeyPair(Uint8List.fromList(public), Uint8List.fromList([...seed, ...public]), 'deckhand'),
    );
  }

  @visibleForTesting
  static Future<PhoneKey> fromSeed(List<int> seed) => _fromSeed(seed);

  final OpenSSHEd25519KeyPair _pair;

  SSHIdentity get identity => SSHIdentity.custom(type: _pair.type, publicKey: _pair.toPublicKey(), signer: _pair.sign);

  /// As it stands in authorized_keys, without a comment.
  late final String publicKey = 'ssh-ed25519 ${base64.encode(_pair.toPublicKey().encode())}';

  @override
  String toString() => 'PhoneKey';
}

final phoneKeysProvider = Provider<PhoneKeys>((ref) => PhoneKeys(ref.watch(secureStoreProvider)));

class PhoneKeys {
  PhoneKeys(this._store);
  static const storageKey = 'ssh.phone-key.v1';
  final SecureStore _store;
  Future<PhoneKey>? _creating;

  /// Null when no key has been made yet.
  Future<PhoneKey?> load() async {
    final raw = await _store.read(storageKey);
    if (raw == null) return null;
    try {
      final seed = base64.decode(raw);
      return seed.length == 32 ? await PhoneKey._fromSeed(seed) : null;
    } on FormatException {
      return null;
    }
  }

  /// Two screens asking at once must not end up with different keys.
  Future<PhoneKey> loadOrCreate() => _creating ??= _loadOrCreate().whenComplete(() => _creating = null);

  Future<PhoneKey> _loadOrCreate() async => await load() ?? await replace();

  /// Makes a new key and drops the old one. Every server has to allow the new one first: see OldKeys.replace.
  Future<PhoneKey> replace() async {
    final seed = await (await Ed25519().newKeyPair()).extractPrivateKeyBytes();
    await _store.write(storageKey, base64.encode(seed));
    return PhoneKey._fromSeed(seed);
  }

  /// Drops the private half. What was allowed on servers is useless without it.
  Future<void> forget() => _store.delete(storageKey);
}
