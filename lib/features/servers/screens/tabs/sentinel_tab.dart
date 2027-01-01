import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/api/json.dart';
import '../../../../core/format/format.dart';
import '../../../../ui/ui.dart';
import '../../data/server.dart';
import '../../data/servers_repository.dart';
import '../../widgets/common.dart';

class SentinelTab extends ConsumerWidget {
  const SentinelTab(this.server, {super.key});
  final Server server;

  PartKey get _part => (server.uuid, ServerPart.sentinel);

  static ResourceStatus _status(Json s) {
    if (s.boolean('is_sentinel_enabled') != true) return const ResourceStatus('Off', Tone.neutral);
    final at = s.date('sentinel_updated_at');
    final every = s.integer('sentinel_push_interval_seconds') ?? 60;
    // Coolify also allows for a few missed reports.
    final late = at == null || DateTime.now().difference(at) > Duration(seconds: every * 3 + 30);
    return late ? const ResourceStatus('Out of sync', Tone.warning) : const ResourceStatus('In sync', Tone.success);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => PartView(
    _part,
    builder: (context, s) {
      Future<void> save(Map<String, Object?> changes) => ref.savePart(_part, changes);
      return [
        AppSection(
          title: 'Sentinel',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StatusBadge(_status(s)),
              const SizedBox(height: 4),
              Text('Last report: ${timeAgo(s.date('sentinel_updated_at'))}', style: context.t.dim),
              Text('Sentinel watches the server and its containers, and collects metrics.', style: context.t.caption),
            ],
          ),
        ),
        EditableSection(
          title: 'Connection',
          savedText: 'Saved. Sentinel restarts with it.',
          values: s,
          onSave: save,
          fields: [
            secretField(
              s,
              'sentinel_custom_url',
              'Coolify URL',
              kind: FieldKind.text,
              help: 'Where Sentinel reports to. It must be reachable from the server.',
            ),
            secretField(s, 'sentinel_token', 'Sentinel token', required: true),
            const FieldSpec('is_sentinel_debug_enabled', 'Debug logging', kind: FieldKind.toggle),
          ],
        ),
        EditableSection(
          title: 'Metrics',
          savedText: 'Saved. Sentinel restarts with it.',
          values: s,
          onSave: save,
          fields: [
            const FieldSpec('is_metrics_enabled', 'Collect metrics', kind: FieldKind.toggle),
            numberField(
              'sentinel_metrics_refresh_rate_seconds',
              'Refresh rate (seconds)',
              help: 'How often it measures.',
            ),
            numberField('sentinel_metrics_history_days', 'History (days)', help: 'How long measurements are kept.'),
            numberField('sentinel_push_interval_seconds', 'Report interval (seconds)', min: 10),
          ],
        ),
        EditableSection(
          title: 'Traffic analytics',
          values: s,
          onSave: save,
          fields: [
            numberField(
              'traffic_topn',
              'Top-N cap',
              max: 1000,
              help: 'The most different paths, countries or browsers to keep. The rest counts as Other.',
            ),
            numberField(
              'traffic_sample_threshold',
              'Sample threshold',
              min: 0,
              help: 'Requests a second above which only a sample is counted. 0 counts everything.',
            ),
            numberField('traffic_retention_1h_days', 'Hourly retention (days)', max: 365),
            numberField('traffic_retention_1d_days', 'Daily retention (days)', max: 3650),
            const FieldSpec(
              'traffic_ip_mode',
              'Client IP addresses',
              kind: FieldKind.select,
              options: [Option('full', 'Full'), Option('anonymized', 'Anonymized'), Option('off', 'Not stored')],
              help: 'After a change, Sentinel deletes stored addresses that are no longer allowed.',
            ),
            const FieldSpec(
              'is_geoip_enabled',
              'Geolocation',
              kind: FieldKind.toggle,
              help: 'Finds the country of a visitor.',
            ),
            numberField('geoip_refresh_days', 'GeoIP refresh (days)'),
            secretField(s, 'geoip_maxmind_license_key', 'MaxMind license key', help: 'Optional.'),
          ],
        ),
        WebsiteSection(
          path: '/server/${server.uuid}',
          text:
              "Turning Sentinel or traffic analytics on or off, syncing and Sentinel's logs are not part of Coolify's API.",
        ),
      ];
    },
  );
}
