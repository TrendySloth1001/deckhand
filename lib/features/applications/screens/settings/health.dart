import 'package:flutter/material.dart';

import '../../../../ui/ui.dart';
import '../../data/application.dart';
import '../../widgets/settings_card.dart';

List<Widget> healthSettings(AppInfo app) {
  final own = app.values['custom_healthcheck_found'] == true;
  final on = app.values['health_check_enabled'] == true;
  bool http(Map<String, Object?> v) => v['health_check_type'] != 'cmd';
  bool command(Map<String, Object?> v) => !http(v);
  FieldSpec seconds(String key, String label) => FieldSpec(
    key,
    label,
    kind: FieldKind.number,
    required: true,
    validate: (v) => v is int && v > 0 ? null : 'Enter a whole number above 0.',
  );
  return [
    if (own)
      on
          ? const Callout('This health check replaces the one in the Dockerfile.', tone: Tone.warning)
          : const Callout('The health check from the Dockerfile is used. Turning this one on replaces it.'),
    SettingsCard(
      app,
      title: 'Health check',
      subtitle: 'How Coolify knows that it is ready for visitors.',
      fields: [
        const FieldSpec(
          'health_check_enabled',
          'Check its health',
          kind: FieldKind.toggle,
          help: 'While the check fails, nobody can reach the application.',
        ),
        const FieldSpec(
          'health_check_type',
          'Check type',
          kind: FieldKind.select,
          options: [Option('http', 'HTTP request'), Option('cmd', 'Container command')],
        ),
        FieldSpec(
          'health_check_method',
          'Method',
          kind: FieldKind.select,
          visibleWhen: http,
          options: const [
            Option('GET', 'GET'),
            Option('HEAD', 'HEAD'),
            Option('POST', 'POST'),
            Option('OPTIONS', 'OPTIONS'),
          ],
        ),
        FieldSpec(
          'health_check_scheme',
          'Scheme',
          kind: FieldKind.select,
          visibleWhen: http,
          options: const [Option('http', 'HTTP'), Option('https', 'HTTPS')],
        ),
        FieldSpec('health_check_host', 'Host', hint: 'localhost', visibleWhen: http),
        // Text, because the API takes the port as text.
        FieldSpec(
          'health_check_port',
          'Port',
          visibleWhen: http,
          emptyText: 'The first exposed port',
          help: 'Empty uses the first exposed port.',
          validate: checkNumber,
        ),
        FieldSpec('health_check_path', 'Path', hint: '/health', visibleWhen: http),
        FieldSpec(
          'health_check_return_code',
          'Expected code',
          kind: FieldKind.number,
          required: true,
          visibleWhen: http,
          help: '2xx and 3xx always pass. Enter a 4xx or 5xx code to also accept that one.',
          validate: between(100, 599),
        ),
        FieldSpec(
          'health_check_response_text',
          'Expected response text',
          visibleWhen: http,
          emptyText: 'Any',
          help: 'The answer must contain this text.',
        ),
        FieldSpec(
          'health_check_command',
          'Command',
          hint: 'pg_isready -U postgres',
          required: true,
          visibleWhen: command,
          help: 'One command that ends with code 0 when all is well. Signs such as ; | & \$ > < are not allowed.',
        ),
        seconds('health_check_interval', 'Interval (seconds)'),
        seconds('health_check_timeout', 'Timeout (seconds)'),
        seconds('health_check_retries', 'Retries'),
        seconds('health_check_start_period', 'Start period (seconds)'),
      ],
    ),
  ];
}
