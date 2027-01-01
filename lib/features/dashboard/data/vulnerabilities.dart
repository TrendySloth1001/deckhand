import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../../core/format/format.dart';
import '../../../ui/fields.dart';
import '../../../ui/status.dart';
import '../../shared_resource/shared_resource.dart';

/// Worst first, with the website's words.
const securityStatuses = [
  Option('update_now', 'Update now'),
  Option('update_available', 'Update available'),
  Option('no_fix', 'No fix yet'),
  Option('check_needed', 'Check needed'),
  Option('ok', 'No known problems'),
  Option('not_checked', 'Not checked'),
];

const severities = [
  Option('critical', 'Critical'),
  Option('high', 'High'),
  Option('medium', 'Medium'),
  Option('low', 'Low'),
  Option('unknown', 'Unknown'),
];

Tone severityTone(String severity) => switch (severity) {
  'critical' || 'high' => Tone.error,
  'medium' => Tone.warning,
  _ => Tone.neutral,
};

String severityLabel(String s) => severities.where((o) => o.value == s).firstOrNull?.label ?? 'Unknown';

@immutable
class SecurityInfo {
  const SecurityInfo._(this._j);
  factory SecurityInfo.fromJson(Json j) => SecurityInfo._(j);
  final Json _j;

  String get status => _j.str('status') ?? 'not_checked';
  String get label =>
      _j.str('label') ?? securityStatuses.where((o) => o.value == status).firstOrNull?.label ?? 'Unknown';
  Tone get tone => switch (status) {
    'update_now' => Tone.error,
    'update_available' => Tone.warning,
    'ok' => Tone.success,
    _ => Tone.neutral,
  };
  String? get action => _j.str('action');
  String? get checkReason => _j.str('check_reason');
  DateTime? get checkedAt => _j.date('checked_at');
  int get problems => _j.integer('problem_count') ?? 0;
  int get exploited => _j.integer('exploited_count') ?? 0;
  int get critical => _j.integer('critical_count') ?? 0;
  int get high => _j.integer('high_count') ?? 0;
  int get medium => _j.integer('medium_count') ?? 0;
  int countOf(String severity) => switch (severity) {
    'critical' => critical,
    'high' => high,
    'medium' => medium,
    _ => 0,
  };

  /// The operating system of the image no longer gets updates.
  String? get endOfLife {
    final e = _j.object('eol');
    if (e == null) return null;
    return e.str('name') ?? e.str('os') ?? e.str('label') ?? 'The operating system of this image';
  }

  List<({String sentence, String? copy, String? image})> get actions => [
    for (final a in _j.objects('actions'))
      if (a.str('sentence') != null) (sentence: a.str('sentence')!, copy: a.str('copy'), image: a.str('image')),
  ];

  /// For example "4 problems · 1 critical · 2 high".
  String get summary => [
    count(problems, 'problem'),
    if (exploited > 0) '$exploited known exploited',
    if (critical > 0) '$critical critical',
    if (high > 0) '$high high',
    if (medium > 0) '$medium medium',
  ].join(' · ');
}

@immutable
class ResourceSecurity {
  const ResourceSecurity({
    required this.uuid,
    required this.name,
    required this.kind,
    required this.projectUuid,
    required this.serverUuid,
    required this.security,
  });
  factory ResourceSecurity.fromJson(Json j) => ResourceSecurity(
    uuid: j.str('uuid') ?? '',
    name: j.str('name') ?? 'Resource',
    kind: ResourceKind.values.asNameMap()[j.str('type')] ?? ResourceKind.database,
    projectUuid: j.str('project_uuid'),
    serverUuid: j.str('server_uuid'),
    security: SecurityInfo.fromJson(j.object('security') ?? const {}),
  );
  final String uuid, name;
  final ResourceKind kind;
  final String? projectUuid, serverUuid;
  final SecurityInfo security;
}

/// Every resource with its security status, worst first. It also says which project each one is in,
/// which the plain list of resources doesn't.
final securityOverviewProvider = FutureProvider.autoDispose<List<ResourceSecurity>>((ref) async {
  final j = await ref.watch(apiProvider).getObject('/vulnerabilities');
  return [for (final r in j.objects('resources')) ResourceSecurity.fromJson(r)];
});

@immutable
class Finding {
  const Finding._(this._j);
  factory Finding.fromJson(Json j) => Finding._(j);
  final Json _j;

  String get id => _j.str('display_id') ?? _j.str('id') ?? '';
  String? get title => _j.str('title');
  String get severity => _j.str('severity') ?? 'unknown';
  String get package => _j.str('package') ?? '';
  String get version => _j.str('version') ?? '';
  String? get packageType => _j.str('package_type');
  String? get fixedIn => _j.str('fixed_in');
  String get state => _j.str('state') ?? 'no_fix';
  String get stateLabel => findingStates.where((o) => o.value == state).firstOrNull?.label ?? state;
  bool get exploited => _j.boolean('kev') ?? false;
  double? get exploitChance => _j.decimal('epss');
  double? get score => _j.decimal('cvss_score');
  String? get image => _j.str('image_ref');
  List<String> get aliases => [
    for (final a in _j['aliases'] is List ? _j['aliases'] as List : const [])
      if ('$a' != id) '$a',
  ];
  String? get ignoreReason => _j.object('ignore')?.str('reason');
  DateTime? get ignoredUntil => _j.object('ignore')?.date('expires_at');

  /// Only a plain web address, as it is opened outside the app.
  Uri? get advisory {
    final u = Uri.tryParse(_j.str('advisory_url') ?? '');
    return u != null && u.scheme == 'https' && u.host.isNotEmpty ? u : null;
  }
}

const findingStates = [Option('fixed', 'Fix available'), Option('no_fix', 'No fix yet'), Option('ignored', 'Ignored')];

@immutable
class ResourceFindings {
  const ResourceFindings({
    required this.offReason,
    required this.security,
    required this.images,
    required this.findings,
    required this.total,
    required this.perPage,
  });
  final String? offReason;
  final SecurityInfo? security;
  final List<Json> images;
  final List<Finding> findings;
  final int total, perPage;
}

typedef FindingsQuery = ({
  ResourceKind kind,
  String uuid,
  String severity,
  String state,
  String image,
  String search,
  int page,
});

final findingsProvider = FutureProvider.autoDispose.family<ResourceFindings, FindingsQuery>((ref, q) async {
  final j = await ref
      .watch(apiProvider)
      .getObject(
        '/${q.kind.path}/${q.uuid}/vulnerabilities',
        query: {
          'page': q.page,
          'per_page': 50,
          if (q.severity != 'all') 'severity': q.severity,
          if (q.state != 'all') 'state': q.state,
          if (q.image != 'all') 'image': q.image,
          if (q.search.isNotEmpty) 'search': q.search,
        },
      );
  final security = j.object('security');
  final paging = j.object('pagination') ?? const {};
  return ResourceFindings(
    offReason: j.str('off_reason'),
    security: security == null ? null : SecurityInfo.fromJson(security),
    images: j.objects('images'),
    findings: [for (final f in j.objects('findings')) Finding.fromJson(f)],
    total: paging.integer('total') ?? 0,
    perPage: paging.integer('per_page') ?? 50,
  );
});
