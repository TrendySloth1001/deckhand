import 'package:flutter/foundation.dart';

import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/status.dart';
import 'deployments.dart';
import 'overview.dart';

/// Something on the home screen that should be looked at.
@immutable
class AttentionItem {
  const AttentionItem({
    required this.title,
    required this.text,
    required this.tone,
    required this.route,
    this.resource,
  });
  final String title, text, route;
  final Tone tone;

  /// The uuid of the app or database. Null for a server.
  final String? resource;
}

/// Servers first, because a broken server explains most other trouble.
///
/// Coolify doesn't say whether a stopped resource was stopped on purpose, so a stopped one is listed
/// only when its containers had been crashing. A failed deployment counts until a later one works.
List<AttentionItem> findAttention({
  required List<ServerSummary> servers,
  required List<ResourceSummary> resources,
  required List<Deployment> recent,
  DateTime? now,
}) {
  final since = (now ?? DateTime.now()).subtract(const Duration(days: 7));
  final items = [
    for (final s in servers)
      if (!s.ok)
        AttentionItem(
          title: s.name,
          text: 'Server: ${s.status.label.toLowerCase()}',
          tone: s.status.tone,
          route: Routes.server(s.uuid),
        ),
  ];
  for (final r in resources) {
    // Nothing is known about a resource while its server can't be reached.
    if (!r.serverOk) continue;
    final raw = (r.rawStatus ?? '').toLowerCase();
    final (String, Tone)? problem = switch (r.status.label) {
      'Unhealthy' => ('unhealthy', Tone.warning),
      'Degraded' => ('degraded', Tone.warning),
      'Restarting' when r.crashed => ('keeps crashing and restarting', Tone.error),
      'Stopped' when r.crashed || raw.startsWith('dead') => ('stopped after crashing', Tone.error),
      _ => null,
    };
    if (problem != null) {
      items.add(
        AttentionItem(
          title: r.name,
          text: '${r.typeLabel}: ${problem.$1}',
          tone: problem.$2,
          route: r.route,
          resource: r.uuid,
        ),
      );
    }
  }
  final seen = <String>{};
  final newestFirst = [...recent]..sort(byNewest);
  for (final d in newestFirst) {
    // A cancelled deployment changes nothing, so the one before it still counts.
    if (d.status == 'cancelled-by-user' || d.active) continue;
    if (!seen.add('${d.appUuid ?? d.appName}#${d.pullRequest}')) continue;
    final at = d.finishedAt ?? d.createdAt;
    if (d.failed && at != null && at.isAfter(since)) {
      items.add(
        AttentionItem(
          title: d.appName,
          text: 'Deployment failed ${timeAgo(at)}',
          tone: Tone.error,
          route: Routes.deployment(d.uuid),
          resource: d.appUuid ?? '',
        ),
      );
    }
  }
  return items;
}

int byNewest(Deployment a, Deployment b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0));
