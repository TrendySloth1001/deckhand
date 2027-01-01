import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../../core/router.dart';
import '../../../ui/fields.dart';
import 'words.dart';

@immutable
class AuditEvent {
  const AuditEvent._(this.raw);
  factory AuditEvent.fromJson(Json j) => AuditEvent._(j);

  final Json raw;

  String get event => raw.str('event') ?? '';
  String get action => raw.str('action') ?? '';
  String get source => raw.str('source') ?? '';
  DateTime? get at => raw.date('created_at');
  bool get isWarning => const {'warning', 'error', 'critical'}.contains(raw.str('level'));
  String? get resourceName => raw.str('resource_name');
  String? get resourceType => raw.str('resource_type');

  /// What happened. The event's name without its source is used when there is no description.
  String get title =>
      raw.str('description') ?? headline(event.startsWith('$source.') ? event.substring(source.length + 1) : event);

  String get actor => raw.str('actor_name') ?? headline(raw.str('actor_type') ?? 'system');

  /// Without `read:sensitive` these fields are missing altogether.
  bool get isComplete => raw.containsKey('ip_address');

  /// Field, old value and new value.
  List<({String field, String? before, String? after})> get changes {
    final c = raw.object('changes');
    if (c == null) return const [];
    return [
      for (final e in c.entries)
        if (e.value case {'old': final old, 'new': final now})
          (field: headline(e.key), before: _text(old), after: _text(now))
        else
          (field: headline(e.key), before: null, after: _text(e.value)),
    ];
  }

  Json? get metadata {
    final m = raw.object('metadata');
    return m == null || m.isEmpty ? null : m;
  }

  /// The page of what this happened to, if the app has one. It may have been deleted since.
  String? get resourceRoute {
    final uuid = raw.str('resource_uuid');
    if (uuid == null) return null;
    final type = (resourceType ?? '').toLowerCase();
    return switch (type) {
      'application' => Routes.application(uuid),
      'service' => Routes.service(uuid),
      'server' => Routes.server(uuid),
      'project' => Routes.project(uuid),
      _ when type == 'database' || type.startsWith('standalone') => Routes.database(uuid),
      _ => null,
    };
  }

  static String? _text(Object? v) => switch (v) {
    null => null,
    final List l => l.join(', '),
    _ => '$v',
  };
}

typedef AuditQuery = ({String search, String action, String source, int page});

@immutable
class AuditPage {
  const AuditPage({
    required this.events,
    required this.from,
    required this.to,
    required this.total,
    required this.lastPage,
  });
  final List<AuditEvent> events;
  final int from, to, total, lastPage;
}

final auditProvider = FutureProvider.autoDispose.family<AuditPage, AuditQuery>((ref, q) async {
  final j = await ref
      .watch(apiProvider)
      .getObject(
        '/audit-events',
        query: {
          'page': q.page,
          'per_page': 25,
          if (q.search.isNotEmpty) 'search': q.search,
          if (q.action != 'all') 'action': q.action,
          if (q.source != 'all') 'source': q.source,
        },
      );
  return AuditPage(
    events: [for (final e in j.objects('data')) AuditEvent.fromJson(e)],
    from: j.integer('from') ?? 0,
    to: j.integer('to') ?? 0,
    total: j.integer('total') ?? 0,
    lastPage: j.integer('last_page') ?? 1,
  );
});

/// The actions to filter by. Coolify doesn't list them, so they come from the newest events.
final auditActionsProvider = FutureProvider.autoDispose<List<Option<String>>>((ref) async {
  final rows = await ref.watch(apiProvider).getList('/audit-events', query: {'per_page': 100});
  final names = {for (final r in rows) ?r.str('action')}.toList()..sort();
  return [for (final n in names) Option(n, headline(n))];
});

const auditSources = [
  Option('all', 'All sources'),
  Option('ui', 'Web UI'),
  Option('api', 'API'),
  Option('mcp', 'MCP'),
  Option('webhook', 'Webhook'),
  Option('system', 'System'),
  Option('scheduler', 'Scheduler'),
];

String auditSourceLabel(String source) =>
    auditSources.where((o) => o.value == source).firstOrNull?.label ?? headline(source);
