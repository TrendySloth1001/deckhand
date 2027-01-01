import 'dart:io' show InternetAddress;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../../core/auth/session.dart';
import '../../../core/ssh/ssh.dart';
import '../../../core/ssh/ssh_connector.dart';

/// What the terminal needs to know about one of Coolify's servers.
class TerminalServer {
  TerminalServer.fromJson(Json json)
    : uuid = json.str('uuid') ?? '',
      name = json.str('name') ?? 'Server',
      ip = json.str('ip') ?? '',
      port = json.integer('port') ?? 22,
      user = json.str('user') ?? 'root',
      reachable = json.boolean('is_reachable') ?? json.object('settings')?.boolean('is_reachable') ?? true,
      terminalOn = json.object('settings')?.boolean('is_terminal_enabled') ?? true,
      _fingerprints = [
        for (final f in json.object('settings')?['ssh_host_key_fingerprints'] as List? ?? const []) '$f',
      ];

  final String uuid, name, ip, user;
  final int port;

  /// By Coolify. The phone may still get through, or not.
  final bool reachable;

  /// The owner can turn terminals off for a server in Coolify. The app goes along with that.
  final bool terminalOn;
  final List<String> _fingerprints;

  /// Coolify reaches its own server by a name that means nothing outside of it.
  bool get onlyInsideCoolify =>
      ip == 'host.docker.internal' || ip == 'localhost' || ip == '::1' || ip.startsWith('127.');

  /// A Coolify's own name mostly leads to Cloudflare or another proxy, which carries web pages but not SSH.
  /// So the host stays empty then, and only an IP address is taken over.
  SshTarget suggestion(String coolifyHost) => SshTarget(
    serverUuid: uuid,
    host: !onlyInsideCoolify ? ip : (InternetAddress.tryParse(coolifyHost) == null ? '' : coolifyHost),
    port: port,
    user: user,
  );

  /// Whether Coolify trusts the same key. Null when Coolify has none on record.
  bool? knows(HostKey key) {
    String plain(String s) => s.replaceAll('=', '').trim();
    return _fingerprints.isEmpty ? null : _fingerprints.any((f) => plain(f).contains(plain(key.fingerprint)));
  }
}

final terminalServersProvider = FutureProvider.autoDispose<List<TerminalServer>>(
  (ref) async => [for (final j in await ref.watch(apiProvider).getList('/servers')) TerminalServer.fromJson(j)],
);

final terminalServerProvider = FutureProvider.autoDispose.family<TerminalServer, String>((ref, uuid) async {
  final all = await ref.watch(terminalServersProvider.future);
  return all.where((s) => s.uuid == uuid).firstOrNull ??
      (throw const ApiException(ApiErrorKind.notFound, 'This server no longer exists in Coolify.'));
});

/// Where to connect as long as nobody has said otherwise.
final suggestedTargetProvider = FutureProvider.autoDispose.family<SshTarget, String>((ref, uuid) async {
  final host = ref.watch(sessionProvider.select((s) => s.value?.active?.host)) ?? '';
  return (await ref.watch(terminalServerProvider(uuid).future)).suggestion(host);
});
