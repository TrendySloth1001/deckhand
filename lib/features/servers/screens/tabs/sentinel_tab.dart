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
              'Measure every',
              unit: 'second',
              help: 'How often it measures.',
            ),
            numberField(
              'sentinel_metrics_history_days',
              'Keep measurements for',
              unit: 'day',
              help: 'How long measurements are kept.',
            ),
            numberField(
              'sentinel_push_interval_seconds',
              'Report every',
              unit: 'second',
              min: 10,
              help: 'How often it sends its numbers to Coolify.',
            ),
          ],
        ),
        EditableSection(
          title: 'Traffic analytics',
          values: s,
          onSave: save,
          fields: [
            numberField(
              'traffic_topn',
              'Entries to keep per list',
              max: 1000,
              help: 'The most paths, countries or browsers in one list. The rest counts as Other.',
            ),
            numberField(
              'traffic_sample_threshold',
              'Count every request up to',
              min: 0,
              help: 'Requests a second. Above it, only some are counted. 0 always counts everything.',
              display: (v) => v == 0 ? 'No limit' : '$v a second',
            ),
            numberField(
              'traffic_retention_1h_days',
              'Keep hourly numbers for',
              unit: 'day',
              max: 365,
              help: 'One number an hour, for the recent past.',
            ),
            numberField(
              'traffic_retention_1d_days',
              'Keep daily numbers for',
              unit: 'day',
              max: 3650,
              help: 'One number a day, for further back.',
            ),
            const FieldSpec(
              'traffic_ip_mode',
              'Client IP addresses',
              kind: FieldKind.select,
              options: [Option('full', 'Full'), Option('anonymized', 'Anonymized'), Option('off', 'Not stored')],
              help: 'After a change, Sentinel deletes stored addresses that are no longer allowed.',
            ),
            const FieldSpec(
              'is_geoip_enabled',
              'Visitor countries',
              kind: FieldKind.toggle,
              help: 'Finds the country of a visitor by the IP address.',
            ),
            numberField(
              'geoip_refresh_days',
              'Update the country list every',
              unit: 'day',
              help: 'The list that says which address is in which country.',
            ),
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
