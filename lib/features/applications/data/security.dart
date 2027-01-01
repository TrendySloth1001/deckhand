import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../../ui/status.dart';

Tone securityTone(String? status) => switch (status) {
  'update_now' => Tone.error,
  'update_available' || 'check_needed' => Tone.warning,
  'ok' => Tone.success,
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

class AppSecurity {
  AppSecurity(Json j)
    : offReason = j.str('off_reason'),
      images = [for (final i in j.objects('images')) ScannedImage(i)],
      total = j.object('pagination')?.integer('total') ?? 0,
      summary = j.object('security');

  /// `server` or `application` when scanning is turned off there.
  final String? offReason;
  final List<ScannedImage> images;
  final int total;

  /// Null until the first scan.
  final Json? summary;
}

/// The state of the newest scan. The list itself is on the Vulnerabilities page.
final appSecurityProvider = FutureProvider.autoDispose.family<AppSecurity, String>(
  (ref, uuid) async => AppSecurity(
    await ref.watch(apiProvider).getObject('/applications/$uuid/vulnerabilities', query: {'page': 1, 'per_page': 1}),
  ),
);
