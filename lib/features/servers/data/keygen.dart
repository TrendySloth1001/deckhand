import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:dartssh2/dartssh2.dart';

/// Makes a new Ed25519 key on the phone, as PEM text. Coolify's API can only store keys, not make them.
Future<String> generatePrivateKey(String comment) async {
  final pair = await Ed25519().newKeyPair();
  final seed = await pair.extractPrivateKeyBytes();
  final public = (await pair.extractPublicKey()).bytes;
  // OpenSSH keeps the public half behind the seed.
  return OpenSSHEd25519KeyPair(Uint8List.fromList(public), Uint8List.fromList([...seed, ...public]), comment).toPem();
}
