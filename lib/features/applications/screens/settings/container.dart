import 'package:flutter/material.dart';

import '../../../../ui/ui.dart';
import '../../data/application.dart';
import '../../widgets/settings_card.dart';

List<Widget> containerSettings(AppInfo app) {
  bool fixedName(Map<String, Object?> v) => v['is_consistent_container_name_enabled'] == true;
  bool gpu(Map<String, Object?> v) => v['is_gpu_enabled'] == true;
  return [
    if (!app.isCompose)
      SettingsCard(
        app,
        title: 'Docker options',
        fields: const [
          FieldSpec(
            'custom_docker_run_options',
            'Custom Docker options',
            kind: FieldKind.multiline,
            hint: '--cap-add SYS_ADMIN --ulimit nofile=1024:1024',
            emptyText: 'None',
            help: 'Options for docker run. Not all of them are supported.',
          ),
        ],
      ),
    SettingsCard(
      app,
      title: 'Container',
      fields: [
        choice(
          'is_consistent_container_name_enabled',
          'Container naming',
          on: 'Consistent name (no rolling updates)',
          off: 'Generated name (rolling updates)',
        ),
        FieldSpec('custom_internal_name', 'Custom container name', visibleWhen: fixedName, emptyText: app.uuid),
        FieldSpec(
          'custom_container_name_prefix',
          'Container name prefix',
          hint: 'my-api',
          visibleWhen: (v) => !fixedName(v),
          emptyText: 'None',
        ),
        FieldSpec(
          'stop_grace_period',
          'Stop grace period (seconds)',
          kind: FieldKind.number,
          emptyText: 'Default',
          help: 'How long it gets to shut down. Empty uses the default.',
          validate: between(1, 3600),
        ),
        if (!app.isCompose)
          FieldSpec(
            'rolling_update_drain_seconds',
            'Rolling update drain time (seconds)',
            kind: FieldKind.number,
            help: 'How long the old container keeps running once the new one is healthy. 0 turns the wait off.',
            validate: between(0, 300),
          ),
        FieldSpec(
          'max_restart_count',
          'Max restart count',
          kind: FieldKind.number,
          help: 'Coolify stops it after this many restarts. 0 means no limit.',
          validate: (v) => v == null || v is int && v >= 0 ? null : 'Enter 0 or more.',
        ),
        choice(
          'is_log_drain_enabled',
          'Log drain',
          on: 'Send logs to the log drain endpoint',
          off: 'Disabled',
          help: 'The endpoint is set in the settings of the server.',
        ),
      ],
    ),
    SettingsCard(
      app,
      title: 'Labels',
      private: true,
      fields: [
        if (!app.isCompose)
          choice(
            'is_container_label_readonly_enabled',
            'Label management',
            on: 'Managed by Coolify (auto-generated)',
            off: 'Managed by hand',
            help: 'Going back to Coolify replaces your own labels. A wrong label can break the proxy.',
          ),
        choice(
          'is_container_label_escape_enabled',
          'Special characters',
          on: r'Escape special characters ($ becomes $$)',
          off: 'Keep unescaped (allow env variables)',
        ),
        if (!app.isCompose)
          FieldSpec(
            'custom_labels',
            'Active labels',
            kind: FieldKind.code,
            editable: app.labelsByHand,
            emptyText: 'None',
          ),
      ],
    ),
    if (!app.isCompose)
      SettingsCard(
        app,
        title: 'GPU',
        fields: [
          const FieldSpec('is_gpu_enabled', 'GPU access', kind: FieldKind.toggle),
          FieldSpec('gpu_driver', 'GPU driver', visibleWhen: gpu),
          FieldSpec('gpu_count', 'GPU count', visibleWhen: gpu, emptyText: 'All', help: 'A number, or all.'),
          FieldSpec('gpu_device_ids', 'GPU device ids', hint: '0,2', visibleWhen: gpu),
          FieldSpec(
            'gpu_options',
            'GPU options',
            kind: FieldKind.multiline,
            hint: 'key=value',
            visibleWhen: gpu,
            help: 'One key=value per line.',
          ),
        ],
      ),
  ];
}
