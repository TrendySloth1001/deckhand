import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../../ui/status.dart';

const findingsPerPage = 20;

typedef FindingsQuery = ({String uuid, String state, String severity, String search, int page});

Tone securityTone(String? status) => switch (status) {
  'update_now' => Tone.error,
  'update_available' || 'check_needed' => Tone.warning,
  'ok' => Tone.success,
  _ => Tone.neutral,
};

Tone severityTone(String severity) => switch (severity) {
  'critical' || 'high' => Tone.error,
  'medium' => Tone.warning,
  _ => Tone.neutral,
};

class ScannedImage {
  ScannedImage(Json j)
    : ref = j.str('image_ref') ?? '',
      status = j.str('security_status'),
      failed = j.str('error_code') != null,
      truncated = j.boolean('truncated') ?? false;
  final String ref;
  final String? status;
  final bool failed, truncated;
}

class Finding {
  Finding(Json j)
    : id = j.str('display_id') ?? j.str('id') ?? '',
      title = j.str('title'),
      severity = j.str('severity') ?? 'unknown',
      package = j.str('package') ?? '',
      version = j.str('version') ?? '',
      fixedIn = j.str('fixed_in'),
      exploited = j.boolean('kev') ?? false,
      score = j.decimal('cvss_score'),
      likelihood = j.decimal('epss'),
      image = j.str('image_ref'),
      link = j.str('advisory_url'),
      aliases = [for (final a in j['aliases'] is List ? j['aliases'] as List : const []) '$a'],
      ignoredFor = j.object('ignore')?.str('reason'),
      ignored = j.str('state') == 'ignored',
      ignoredUntil = j.object('ignore')?.date('expires_at');
  final String id, severity, package, version;
  final String? title, fixedIn, image, link, ignoredFor;
  final bool exploited, ignored;
  final double? score, likelihood;
  final List<String> aliases;
  final DateTime? ignoredUntil;
}

class AppSecurity {
  AppSecurity(Json j)
    : offReason = j.str('off_reason'),
      images = [for (final i in j.objects('images')) ScannedImage(i)],
      findings = [for (final f in j.objects('findings')) Finding(f)],
      total = j.object('pagination')?.integer('total') ?? 0,
      summary = j.object('security');

  /// `server` or `application` when scanning is turned off there.
  final String? offReason;
  final List<ScannedImage> images;
  final List<Finding> findings;
  final int total;

  /// Null until the first scan.
  final Json? summary;
}

final appSecurityProvider = FutureProvider.autoDispose.family<AppSecurity, FindingsQuery>((ref, q) async {
  return AppSecurity(
    await ref
        .watch(apiProvider)
        .getObject(
          '/applications/${q.uuid}/vulnerabilities',
          query: {
            if (q.state.isNotEmpty) 'state': q.state,
            if (q.severity.isNotEmpty) 'severity': q.severity,
            if (q.search.isNotEmpty) 'search': q.search,
            'page': q.page,
            'per_page': findingsPerPage,
          },
        ),
  );
});
