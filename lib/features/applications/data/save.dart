import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../ui/sheets.dart';
import 'repository.dart';

const _base64 = {'dockerfile', 'custom_labels', 'custom_nginx_configuration'};

/// Coolify refuses an empty value for these. Its website fills in the same defaults.
const _whenEmpty = <String, Object>{
  'git_commit_sha': 'HEAD',
  'base_directory': '/',
  'health_check_path': '/',
  'health_check_host': 'localhost',
  'limits_memory': '0',
  'limits_memory_swap': '0',
  'limits_memory_reservation': '0',
  'limits_cpus': '0',
  'limits_memory_swappiness': 60,
  'limits_cpu_shares': 1024,
  'max_restart_count': 0,
  'rolling_update_drain_seconds': 0,
};

/// Settings that Coolify itself reads, so the running container doesn't need them.
const _appliesAtOnce = {
  'name',
  'description',
  'is_auto_deploy_enabled',
  'is_auto_cancel_queued_deployments_enabled',
  'is_auto_cancel_building_deployments_enabled',
  'is_preview_deployments_enabled',
  'is_pr_deployments_public_enabled',
  'preview_url_template',
  'watch_paths',
  'docker_images_to_keep',
  'max_restart_count',
  'stop_grace_period',
  'rolling_update_drain_seconds',
  'is_image_scan_enabled',
  'manual_webhook_secret_github',
  'manual_webhook_secret_gitlab',
  'manual_webhook_secret_bitbucket',
  'manual_webhook_secret_gitea',
};

/// Turns what a form gives into what PATCH /applications takes.
Json applicationBody(Map<String, Object?> changes) {
  final body = <String, dynamic>{
    for (final e in changes.entries)
      if (e.key != 'site_type')
        e.key: switch (e.value ?? _whenEmpty[e.key]) {
          final String s when _base64.contains(e.key) => base64Encode(utf8.encode(s)),
          final v => v,
        },
  };
  if (changes['site_type'] case final String type) {
    body['is_static'] = type != 'dynamic';
    body['is_spa'] = type == 'spa';
  }
  // The website does the same when the build type changes.
  if (changes['build_pack'] case final String pack) {
    if (pack != 'nixpacks' && pack != 'railpack') body['is_static'] = false;
    if (pack == 'static') body['ports_exposes'] = '80';
  }
  return body;
}

/// Saves settings, asks when a domain is already used elsewhere, and notes that a redeploy is needed.
Future<void> saveApplication(BuildContext context, WidgetRef ref, String uuid, Map<String, Object?> changes) async {
  final repo = ref.read(applicationRepositoryProvider);
  final needed = ref.read(redeployNeededProvider.notifier);
  final body = applicationBody(changes);
  await sendWithDomainCheck(context, body, (b) => repo.update(uuid, b));
  if (body.keys.any((k) => !_appliesAtOnce.contains(k))) needed.add(uuid);
  if (context.mounted) ref.invalidate(applicationProvider(uuid));
}

/// Sends [body], and again with `force_domain_override` if the person accepts a domain conflict.
Future<void> sendWithDomainCheck(BuildContext context, Json body, Future<void> Function(Json) send) async {
  try {
    await send(body);
  } on ApiException catch (e) {
    if (e.status != 409 || e.conflicts.isEmpty || !context.mounted) rethrow;
    final used = {
      for (final c in e.conflicts)
        c.str('message') ?? '${c.str('domain')} is already used by ${c.str('resource_name') ?? 'something else'}',
    };
    final ok = await confirmAction(
      context,
      title: 'Domain already in use',
      text: '${used.join('\n')}\n\nIf two resources share a domain, visitors can end up at either of them.',
      button: 'Save anyway',
      danger: true,
    );
    if (ok == null) {
      throw const ApiException(ApiErrorKind.validation, 'Not saved, because the domain is already in use.');
    }
    await send({...body, 'force_domain_override': true});
  }
}
