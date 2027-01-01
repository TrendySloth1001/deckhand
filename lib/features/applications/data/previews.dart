import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/providers.dart';
import '../../../ui/status.dart';
import 'application.dart';
import 'compose.dart';

class AppPreview {
  AppPreview(Json j)
    : pr = j.integer('pull_request_id') ?? 0,
      url = j.str('pull_request_html_url'),
      gitType = j.str('git_type'),
      rawStatus = j.str('status'),
      ownDomains = splitDomains(j.str('domains')),
      services = parseComposeDomains(j['docker_compose_domains']),
      ports = DomainPorts(j['domain_port_overrides']),
      dockerTag = j.str('docker_registry_image_tag'),
      createdAt = j.date('created_at'),
      lastOnlineAt = j.date('last_online_at');

  final int pr;
  final String? url, gitType, rawStatus, dockerTag;
  final List<String> ownDomains;
  final List<ComposeService> services;
  final DomainPorts ports;
  final DateTime? createdAt, lastOnlineAt;

  ResourceStatus get status => ResourceStatus.parse(rawStatus);
  List<String> get domains => services.isEmpty ? ownDomains : [for (final s in services) ...s.domains];
}

final previewsProvider = FutureProvider.autoDispose.family<List<AppPreview>, String>((ref, uuid) async {
  ref.refreshEvery(const Duration(seconds: 15));
  return [for (final p in await ref.watch(apiProvider).getList('/applications/$uuid/previews')) AppPreview(p)];
});

final previewProvider = FutureProvider.autoDispose.family<AppPreview, ({String uuid, int pr})>((ref, at) async {
  ref.refreshEvery(const Duration(seconds: 15));
  return AppPreview(await ref.watch(apiProvider).getObject('/applications/${at.uuid}/previews/${at.pr}'));
});
