import 'package:flutter/material.dart';

import '../../../../ui/ui.dart';
import '../../data/application.dart';
import '../../widgets/settings_card.dart';
import '../overview_tab.dart' show buildPackNames;

const _commandHelp = 'Empty lets the build type decide.';
const _watchHelp =
    'Only deploy on a push that changes these files. One pattern per line, with *, ** and ? as wildcards and ! to exclude. The last match wins.';

List<Widget> buildSettings(AppInfo app) => [
  if (app.buildPack == 'nixpacks')
    const Callout('Nixpacks is deprecated. Switch the build type to Railpack.', tone: Tone.warning),
  if (!app.isImage) _build(app),
  if (app.hasDockerfile || app.isHidden('dockerfile') && app.buildPack == 'dockerfile')
    SettingsCard(
      app,
      title: 'Dockerfile',
      private: true,
      subtitle: app.hasDockerfile ? null : 'Only used when the application was made from a pasted Dockerfile.',
      fields: [
        FieldSpec(
          'dockerfile',
          'Dockerfile',
          kind: FieldKind.code,
          required: app.hasDockerfile,
          editable: app.hasDockerfile,
        ),
      ],
    ),
  if (app.isCompose) ...[
    SettingsCard(
      app,
      title: 'Compose file',
      private: true,
      subtitle: 'Can contain passwords. Change it in the Git repository.',
      fields: const [
        FieldSpec(
          'docker_compose_raw',
          'As written',
          kind: FieldKind.code,
          editable: false,
          emptyText: 'Not loaded yet',
        ),
        FieldSpec('docker_compose', 'As deployed', kind: FieldKind.code, editable: false, emptyText: 'Not loaded yet'),
      ],
    ),
  ] else
    _image(app),
  if (app.isStatic)
    SettingsCard(
      app,
      title: 'Nginx',
      fields: const [
        FieldSpec(
          'custom_nginx_configuration',
          'Custom Nginx configuration',
          kind: FieldKind.code,
          emptyText: 'The default is used',
        ),
      ],
    ),
  _commands(app),
];

Widget _build(AppInfo app) {
  bool pack(Map<String, Object?> v, Set<String> packs) => packs.contains(v['build_pack'] ?? app.buildPack);
  bool commands(Map<String, Object?> v) => pack(v, const {'nixpacks', 'railpack'});
  bool compose(Map<String, Object?> v) => pack(v, const {'dockercompose'});
  return SettingsCard(
    app,
    title: 'Build',
    fields: [
      FieldSpec(
        'build_pack',
        'Build type',
        kind: FieldKind.select,
        required: true,
        editable: app.isGit,
        options: [
          for (final e in buildPackNames.entries)
            if (e.key != 'dockerimage') Option(e.key, e.key == 'nixpacks' ? 'Nixpacks (deprecated)' : e.value),
        ],
      ),
      FieldSpec(
        'site_type',
        'Site type',
        kind: FieldKind.select,
        visibleWhen: commands,
        help: 'Static serves the built files. SPA also sends every address to index.html.',
        options: const [
          Option('dynamic', 'Dynamic'),
          Option('static', 'Static'),
          Option('spa', 'SPA (single-page application)'),
        ],
      ),
      if (app.isStatic)
        const FieldSpec(
          'static_image',
          'Web server',
          kind: FieldKind.select,
          options: [Option('nginx:alpine', 'nginx:alpine')],
        ),
      const FieldSpec('base_directory', 'Base directory', hint: '/', help: 'Where in the repository to build.'),
      FieldSpec(
        'publish_directory',
        'Publish directory',
        hint: '/dist',
        visibleWhen: (v) => commands(v) || pack(v, const {'static'}),
        help: 'Where the built files are. Needed for a static site.',
      ),
      if (!app.hasDockerfile)
        FieldSpec(
          'dockerfile_location',
          'Dockerfile location',
          hint: '/Dockerfile',
          required: true,
          visibleWhen: (v) => pack(v, const {'dockerfile'}),
        ),
      FieldSpec(
        'dockerfile_target_build',
        'Docker build stage target',
        visibleWhen: (v) => pack(v, const {'dockerfile'}),
        help: 'For a Dockerfile with more than one stage.',
      ),
      FieldSpec('install_command', 'Install command', visibleWhen: commands, help: _commandHelp),
      FieldSpec('build_command', 'Build command', visibleWhen: commands, help: _commandHelp),
      FieldSpec('start_command', 'Start command', visibleWhen: commands, help: _commandHelp),
      FieldSpec(
        'docker_compose_location',
        'Docker Compose location',
        hint: '/docker-compose.yaml',
        required: true,
        visibleWhen: compose,
      ),
      FieldSpec(
        'docker_compose_custom_build_command',
        'Custom build command',
        hint: 'docker compose build',
        visibleWhen: compose,
      ),
      FieldSpec(
        'docker_compose_custom_start_command',
        'Custom start command',
        hint: 'docker compose up -d',
        visibleWhen: compose,
      ),
      FieldSpec(
        'is_preserve_repository_enabled',
        'Keep the repository during deployment',
        kind: FieldKind.toggle,
        visibleWhen: compose,
        help: 'Copies the repository to the folder of the deployment.',
      ),
      if (app.isGit)
        const FieldSpec('watch_paths', 'Watch paths', kind: FieldKind.multiline, hint: 'src/**', help: _watchHelp),
      FieldSpec(
        'use_build_server',
        'Use a build server',
        kind: FieldKind.toggle,
        visibleWhen: (v) => !compose(v),
        help: 'Builds on a server whose role is Builds only, if there is one.',
      ),
    ],
  );
}

Widget _image(AppInfo app) => SettingsCard(
  app,
  title: app.isImage ? 'Image' : 'Image registry',
  fields: [
    FieldSpec(
      'docker_registry_image_name',
      'Image',
      hint: 'ghcr.io/your-org/your-app',
      required: app.isImage,
      emptyText: 'Not pushed to a registry',
      help: app.isImage ? null : 'Empty means the built image is not pushed to a registry.',
    ),
    FieldSpec(
      'docker_registry_image_tag',
      'Tag',
      hint: 'latest',
      help: app.isImage
          ? 'A tag such as v1.2.3, or a hash that starts with sha256-'
          : 'An extra tag for the built image. The commit stays a tag too.',
    ),
  ],
);

Widget _commands(AppInfo app) => SettingsCard(
  app,
  title: 'Deployment commands',
  fields: [
    const FieldSpec(
      'pre_deployment_command',
      'Pre-deployment',
      hint: 'php artisan migrate',
      help: 'Runs in the old container before the deployment starts.',
    ),
    if (app.isCompose)
      const FieldSpec(
        'pre_deployment_command_container',
        'Pre-deployment container',
        help: 'Can be empty if there is only one container.',
      ),
    const FieldSpec(
      'post_deployment_command',
      'Post-deployment',
      hint: 'php artisan migrate',
      help: 'Runs in the new container after the deployment.',
    ),
    if (app.isCompose)
      const FieldSpec(
        'post_deployment_command_container',
        'Post-deployment container',
        help: 'Can be empty if there is only one container.',
      ),
  ],
);
