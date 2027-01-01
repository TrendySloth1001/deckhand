import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../ui/ui.dart';
import '../../data/server.dart';
import '../../data/servers_repository.dart';
import '../../widgets/common.dart';
import '../../widgets/secret_code.dart';

class LogDrainsTab extends ConsumerWidget {
  const LogDrainsTab(this.server, {super.key});
  final Server server;

  PartKey get _part => (server.uuid, ServerPart.drains);

  @override
  Widget build(BuildContext context, WidgetRef ref) => PartView(
    _part,
    builder: (context, s) {
      Widget drain(String title, String switchField, List<FieldSpec> fields, {String? subtitle}) => EditableSection(
        title: title,
        subtitle: subtitle,
        values: s,
        onSave: (changes) => ref.savePart(_part, changes),
        fields: [
          FieldSpec(switchField, 'Send logs', kind: FieldKind.toggle),
          ...fields,
        ],
      );
      return [
        const Callout(
          'Sends the logs of containers to one other place. Turn off the current one before you turn on another.',
        ),
        AppGrid(
          minWidth: 440,
          children: [
            drain('New Relic', 'is_logdrain_newrelic_enabled', [
              secretField(s, 'logdrain_newrelic_license_key', 'License key'),
              const FieldSpec(
                'logdrain_newrelic_base_uri',
                'Endpoint',
                hint: 'https://log-api.eu.newrelic.com/log/v1',
                help: 'The EU or US address of the New Relic Log API.',
              ),
            ]),
            drain('Axiom', 'is_logdrain_axiom_enabled', [
              secretField(s, 'logdrain_axiom_api_key', 'API key'),
              const FieldSpec('logdrain_axiom_dataset_name', 'Dataset name'),
              const FieldSpec('logdrain_axiom_domain', 'Edge domain', hint: 'us-east-1.aws.edge.axiom.co'),
            ]),
            drain(
              'Amazon CloudWatch Logs',
              'is_logdrain_cloudwatch_enabled',
              const [
                FieldSpec('logdrain_cloudwatch_group', 'Log group', hint: '/coolify/production'),
                FieldSpec('logdrain_cloudwatch_stream_prefix', 'Log stream prefix', hint: 'docker/'),
                FieldSpec('logdrain_cloudwatch_region', 'Region', hint: 'us-east-1'),
              ],
              subtitle: 'Docker on the server needs AWS credentials of its own.',
            ),
            SecretCodeSection(
              title: 'Custom Fluent Bit',
              values: s,
              onSave: (changes) => ref.savePart(_part, changes),
              fields: [
                const FieldSpec('is_logdrain_custom_enabled', 'Send logs', kind: FieldKind.toggle),
                secretField(
                  s,
                  'logdrain_custom_config',
                  'Fluent Bit configuration',
                  kind: FieldKind.code,
                  help: 'It needs an [INPUT] section with Name forward.',
                ),
                secretField(s, 'logdrain_custom_config_parser', 'Parser configuration', kind: FieldKind.code),
              ],
            ),
          ],
        ),
        if (!server.ready) const Callout('Validate this server before you set up a log drain.', tone: Tone.warning),
      ];
    },
  );
}
