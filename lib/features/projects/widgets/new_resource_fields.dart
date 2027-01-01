import 'dart:convert';

import '../../../ui/ui.dart';
import '../data/git_sources.dart';
import '../data/new_resource.dart';
import 'details_sections.dart';

/// The form for one [NewType], and what to send for it.
class NewResourceForm {
  const NewResourceForm({required this.fields, required this.initial, this.always = const {}});

  factory NewResourceForm.of(
    NewType type, {
    GitSource? source,
    GitRepository? repository,
    String? branch,
    String? service,
    List<PrivateKeyItem> keys = const [],
    bool withDomain = false,
  }) {
    const common = [_name, descriptionField];
    return switch (type) {
      NewType.publicGit || NewType.githubApp || NewType.giteaApp || NewType.deployKey => NewResourceForm(
        fields: [
          if (type == NewType.deployKey) _privateKey(keys),
          _repository(type),
          const FieldSpec('git_branch', 'Branch', required: true, validate: _noSpaces),
          ..._build,
          if (withDomain) _domain,
          ...common,
          _deployNow,
        ],
        initial: {
          'git_repository': repository?.fullName,
          'git_branch': branch ?? repository?.defaultBranch ?? 'main',
          'private_key_uuid': keys.length == 1 ? keys.first.uuid : null,
          'build_pack': 'railpack',
          'ports_exposes': '3000',
          'base_directory': '/',
          'publish_directory': '/dist',
          'dockerfile_location': '/Dockerfile',
          'docker_compose_location': '/docker-compose.yaml',
        },
        always: {
          if (type == NewType.githubApp) 'github_app_uuid': source?.uuid,
          if (type == NewType.giteaApp) 'gitea_app_uuid': source?.uuid,
        },
      ),
      NewType.dockerfile => const NewResourceForm(
        fields: [
          FieldSpec(
            'dockerfile',
            'Dockerfile',
            kind: FieldKind.code,
            required: true,
            hint: 'FROM nginx\nEXPOSE 80\nCMD ["nginx", "-g", "daemon off;"]',
          ),
          ...common,
          _deployNow,
        ],
        initial: {},
        always: {'health_check_enabled': false},
      ),
      NewType.dockerImage => const NewResourceForm(
        fields: [
          FieldSpec(
            'docker_registry_image_name',
            'Image name',
            required: true,
            hint: 'nginx or ghcr.io/user/app:v1.2.3',
            help: 'You can paste a complete image reference.',
            validate: _noSpaces,
          ),
          FieldSpec(
            'docker_registry_image_tag',
            'Tag',
            hint: 'latest',
            help: 'Leave it empty if the name already has a tag.',
            validate: _noSpaces,
          ),
          _port,
          ...common,
          _deployNow,
        ],
        initial: {'ports_exposes': '80'},
        always: {'health_check_enabled': false},
      ),
      NewType.dockerCompose => const NewResourceForm(
        fields: [
          FieldSpec(
            'docker_compose_raw',
            'Docker Compose file',
            kind: FieldKind.code,
            required: true,
            hint: 'services:\n  app:\n    image: nginx:alpine',
          ),
          ...common,
          _startNow,
        ],
        initial: {},
      ),
      NewType.oneClick => NewResourceForm(
        fields: const [...common, _startNow],
        initial: const {},
        always: {'type': service},
      ),
      _ => NewResourceForm(
        fields: [
          ...common,
          if (_images[type] case final images?)
            FieldSpec('image', 'Image', kind: FieldKind.select, required: true, options: images),
          if (type == NewType.sqlite)
            const FieldSpec(
              'sqlite_databases',
              'Database files',
              hint: 'app.db',
              help: 'File names with commas between them. Leave it empty for the default.',
            ),
          _startNow,
        ],
        initial: {'image': _images[type]?.first.value},
      ),
    };
  }

  final List<FieldSpec> fields;
  final Map<String, Object?> initial;

  /// Sent with every request, without being asked.
  final Map<String, Object?> always;

  /// Turns what was typed into what the API wants.
  Map<String, Object?> body(Map<String, Object?> values) {
    final pack = values['build_pack'];
    final domain = values['domains'];
    final static = pack == 'static' || values['is_static'] == true;
    return {
      ...always,
      ...values,
      if (domain is String) 'domains': fullAddresses(domain).join(','),
      // Nginx serves a static site on port 80.
      if (static) 'ports_exposes': '80',
      // The website turns this off too: most images have no health check.
      if (pack == 'dockerfile') 'health_check_enabled': false,
      for (final key in const ['dockerfile', 'docker_compose_raw'])
        if (values[key] case final String text) key: base64Encode(utf8.encode(text)),
    };
  }
}

/// `shop.example.com` as `https://shop.example.com`, and several apart by commas or spaces.
List<String> fullAddresses(String text) => [
  for (final d in text.split(RegExp(r'[,\s]+')))
    if (d.isNotEmpty) d.contains('://') ? d : 'https://$d',
];

const _domain = FieldSpec(
  'domains',
  'Domain',
  hint: 'shop.example.com',
  help: 'Leave it empty and Coolify makes one. Point the domain to your server yourself.',
  validate: _checkDomains,
  visibleWhen: _notCompose,
);
bool _notCompose(Map<String, Object?> v) => !_isCompose(v);
String? _checkDomains(Object? v) {
  if (v is! String) return null;
  final ok = fullAddresses(v).every((d) {
    final uri = Uri.tryParse(d);
    return uri != null && (uri.scheme == 'https' || uri.scheme == 'http') && uri.host.contains('.');
  });
  return ok ? null : 'Enter a domain such as shop.example.com.';
}

const _name = FieldSpec('name', 'Name', help: 'Leave it empty to get a generated name.', validate: _checkName);
String? _checkName(Object? v) => nameField.validate!(v);

String? _noSpaces(Object? v) => v is String && v.contains(RegExp(r'\s')) ? 'This cannot contain spaces.' : null;

const _deployNow = FieldSpec(
  'instant_deploy',
  'Deploy now',
  kind: FieldKind.toggle,
  help: 'Leave it off to check the settings first.',
);
const _startNow = FieldSpec(
  'instant_deploy',
  'Start now',
  kind: FieldKind.toggle,
  help: 'Leave it off to check the settings first.',
);
const _port = FieldSpec(
  'ports_exposes',
  'Port',
  required: true,
  help: 'The port the application listens on.',
  validate: _checkPorts,
);
String? _checkPorts(Object? v) {
  if (v is! String) return null;
  final ok = v.split(',').every((p) {
    final n = int.tryParse(p.trim());
    return n != null && n > 0 && n < 65536;
  });
  return ok ? null : 'Enter a port from 1 to 65535.';
}

FieldSpec _repository(NewType type) => switch (type) {
  NewType.githubApp || NewType.giteaApp => const FieldSpec(
    'git_repository',
    'Repository',
    required: true,
    hint: 'owner/repository',
    validate: _checkOwnerAndName,
  ),
  NewType.deployKey => const FieldSpec(
    'git_repository',
    'Repository URL',
    required: true,
    hint: 'git@github.com:owner/repository.git',
    help: 'Add the public half of the key to the repository first.',
    validate: _noSpaces,
  ),
  _ => const FieldSpec(
    'git_repository',
    'Repository URL',
    required: true,
    hint: 'https://github.com/owner/repository',
    validate: _checkHttps,
  ),
};

String? _checkOwnerAndName(Object? v) =>
    v is String && !RegExp(r'^[^\s/]+(/[^\s/]+)+$').hasMatch(v) ? 'Write it as owner/repository.' : null;

String? _checkHttps(Object? v) {
  if (v is! String) return null;
  final uri = Uri.tryParse(v);
  return uri == null || !uri.scheme.startsWith('http') || uri.host.isEmpty || v.contains(' ')
      ? 'Enter a full address that starts with https://'
      : null;
}

FieldSpec _privateKey(List<PrivateKeyItem> keys) => FieldSpec(
  'private_key_uuid',
  'Deploy key',
  kind: FieldKind.select,
  required: true,
  help: 'Coolify uses this SSH key to clone the repository.',
  options: [for (final k in keys) Option(k.uuid, k.name)],
);

bool _canBeStatic(Map<String, Object?> v) => v['build_pack'] == 'railpack' || v['build_pack'] == 'nixpacks';
bool _isStatic(Map<String, Object?> v) => _canBeStatic(v) && v['is_static'] == true;
bool _isCompose(Map<String, Object?> v) => v['build_pack'] == 'dockercompose';
bool _isDockerfile(Map<String, Object?> v) => v['build_pack'] == 'dockerfile';

final _build = [
  const FieldSpec(
    'build_pack',
    'Build pack',
    kind: FieldKind.select,
    required: true,
    options: [
      Option('railpack', 'Railpack'),
      Option('nixpacks', 'Nixpacks (deprecated)'),
      Option('static', 'Static'),
      Option('dockerfile', 'Dockerfile'),
      Option('dockercompose', 'Docker Compose'),
    ],
  ),
  const FieldSpec(
    'is_static',
    'Static site',
    kind: FieldKind.toggle,
    help: 'The build makes files for a web server to serve.',
    visibleWhen: _canBeStatic,
  ),
  FieldSpec(
    _port.key,
    _port.label,
    required: true,
    help: _port.help,
    validate: _port.validate,
    visibleWhen: (v) => _isDockerfile(v) || _canBeStatic(v) && !_isStatic(v),
  ),
  const FieldSpec(
    'publish_directory',
    'Publish directory',
    required: true,
    help: 'Where the build puts the finished files.',
    visibleWhen: _isStatic,
  ),
  const FieldSpec(
    'base_directory',
    'Base directory',
    required: true,
    help: 'The folder in the repository to build from.',
    validate: _checkPath,
  ),
  const FieldSpec(
    'dockerfile_location',
    'Dockerfile',
    required: true,
    help: 'Its path, seen from the base directory.',
    validate: _checkPath,
    visibleWhen: _isDockerfile,
  ),
  const FieldSpec(
    'docker_compose_location',
    'Compose file',
    required: true,
    help: 'Its path, seen from the base directory.',
    validate: _checkPath,
    visibleWhen: _isCompose,
  ),
];

String? _checkPath(Object? v) => v is String && !v.startsWith('/') ? 'Start the path with /.' : null;

const _images = <NewType, List<Option<Object>>>{
  NewType.postgresql: [
    Option('postgres:18-alpine', 'PostgreSQL 18'),
    Option('postgres:17-alpine', 'PostgreSQL 17'),
    Option('postgres:16-alpine', 'PostgreSQL 16'),
    Option('supabase/postgres:17.11.0.018', 'Supabase PostgreSQL', help: 'With extensions'),
    Option('postgis/postgis:18-3.7-alpine', 'PostGIS', help: 'For locations and maps'),
    Option('pgvector/pgvector:pg18', 'PGVector 18', help: 'For vector search'),
    Option('pgvector/pgvector:pg17', 'PGVector 17', help: 'For vector search'),
  ],
  NewType.redis: [
    Option('valkey/valkey:9-alpine', 'Valkey 9', help: 'An open-source fork that works with all Redis clients'),
    Option('redis:8', 'Redis 8'),
  ],
};
