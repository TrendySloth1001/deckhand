import 'dart:convert';

import '../../../core/api/json.dart';

export '../../../core/api/json.dart' show Json, JsonRead;

/// Fields that only a token with read:sensitive gets.
const secretFields = {
  'install_command',
  'build_command',
  'start_command',
  'pre_deployment_command',
  'post_deployment_command',
  'docker_compose_custom_start_command',
  'docker_compose_custom_build_command',
  'health_check_command',
  'custom_docker_run_options',
  'custom_nginx_configuration',
  'custom_labels',
  'dockerfile',
  'docker_compose',
  'docker_compose_raw',
  'manual_webhook_secret_github',
  'manual_webhook_secret_gitlab',
  'manual_webhook_secret_bitbucket',
  'manual_webhook_secret_gitea',
  'http_basic_auth_password',
};

/// One application as Coolify sends it, with the questions the screens ask about it.
class AppInfo {
  AppInfo(this.json);

  final Json json;
  late final Json settings = json.object('settings') ?? const {};

  String get uuid => json.str('uuid') ?? '';
  String get name => json.str('name') ?? 'Application';
  String? get status => json.str('status');
  String get buildPack => json.str('build_pack') ?? 'nixpacks';
  int? get environmentId => json.integer('environment_id');

  bool get isCompose => buildPack == 'dockercompose';
  bool get isImage => buildPack == 'dockerimage';
  bool get hasDockerfile => json.str('dockerfile') != null;

  /// Built from a repository, and not from a pasted Dockerfile or a ready image.
  bool get isGit => !isImage && !hasDockerfile;
  bool get hasPreviews => isGit || isImage;
  bool get isStatic => buildPack == 'static' || settings.boolean('is_static') == true;
  bool get canSetCommands => buildPack == 'nixpacks' || buildPack == 'railpack';
  bool get labelsByHand => settings.boolean('is_container_label_readonly_enabled') == false;

  /// For example GithubApp, or null when the repository is cloned without one.
  String? get sourceModel => json.str('source_type')?.split(r'\').last;
  int? get sourceId => json.integer('source_id');

  /// Coolify's built-in "Public GitHub" source has number 0.
  bool get hasGitApp => sourceModel != null && (sourceId ?? 0) != 0;
  bool get usesDeployKey => json.integer('private_key_id') != null;

  /// What a preview must say about its Git host, when the source doesn't already.
  String? get sourceGitType => switch (sourceModel) {
    'GithubApp' => 'github',
    'GitlabApp' => 'gitlab',
    'GiteaApp' => 'gitea',
    _ => null,
  };

  bool get secretsHidden => !json.containsKey('custom_labels');
  bool isHidden(String field) => secretFields.contains(field) && !json.containsKey(field);

  List<String> get domains => splitDomains(json.str('fqdn'));
  Set<String> get noindexDomains => {
    for (final d in _decoded(json['noindex_domains']) is List ? _decoded(json['noindex_domains']) as List : const [])
      '$d',
  };

  /// The port a domain is sent to when it isn't the application's own.
  int? portOf(String domain) {
    final map = _decoded(json['domain_port_overrides']);
    return map is Map ? int.tryParse('${map[domain] ?? ''}') : null;
  }

  /// A domain with its own port, as the API takes it. Without it, saving the list could drop the port.
  String withPort(String domain) {
    final port = portOf(domain), uri = Uri.tryParse(domain);
    return port == null || uri == null || uri.hasPort ? domain : uri.replace(port: port).toString();
  }

  late final List<ComposeService> composeServices = _composeServices();

  /// Every public address, also those of Compose services.
  List<String> get allDomains => isCompose ? [for (final s in composeServices) ...s.domains] : domains;

  List<ComposeService> _composeServices() {
    final saved = parseComposeDomains(json['docker_compose_domains']);
    final names = {...composeServiceNames(json.str('docker_compose_raw') ?? ''), ...saved.map((s) => s.name)};
    return [for (final n in names) saved.where((s) => s.name == n).firstOrNull ?? ComposeService(n, const [], null)];
  }

  /// Everything a settings form can show, by the name the API takes.
  late final Map<String, Object?> values = {
    for (final e in settings.entries) e.key: _plain(settings, e.key),
    for (final e in json.entries)
      if (e.key != 'settings') e.key: _plain(json, e.key),
    'use_build_server': settings.boolean('is_build_server_enabled'),
    'site_type': settings.boolean('is_spa') == true && settings.boolean('is_static') == true
        ? 'spa'
        : settings.boolean('is_static') == true
        ? 'static'
        : 'dynamic',
  };

  static final _switch = RegExp(r'^(is|use|inject|include|disable|redact|connect)_|_enabled$');
  static Object? _plain(Json j, String k) => _switch.hasMatch(k) ? j.boolean(k) : j[k];
}

class ComposeService {
  const ComposeService(this.name, this.domains, this.redirect);
  final String name;
  final List<String> domains;
  final String? redirect;
}

List<String> splitDomains(String? text) => [
  for (final d in (text ?? '').split(RegExp(r'[,\s]+')))
    if (d.isNotEmpty) d,
];

Object? _decoded(Object? v) {
  if (v is! String) return v;
  try {
    return jsonDecode(v);
  } on FormatException {
    return null;
  }
}

/// Applications send a map by service name as text, and previews send a list.
List<ComposeService> parseComposeDomains(Object? raw) {
  ComposeService one(String name, Object? v) => ComposeService(
    name,
    splitDomains(v is Map ? v['domain']?.toString() : v?.toString()),
    v is Map ? v['redirect']?.toString() : null,
  );
  return switch (_decoded(raw)) {
    final Map m => [for (final e in m.entries) one('${e.key}', e.value)],
    final List l => [
      for (final e in l)
        if (e is Map) one('${e['name']}', e),
    ],
    _ => const [],
  };
}

/// The names under `services:` in a Compose file. Enough for that, without a YAML library.
List<String> composeServiceNames(String yaml) {
  final names = <String>[];
  var inside = false;
  int? indent;
  for (final line in const LineSplitter().convert(yaml)) {
    final text = line.trimLeft();
    if (text.isEmpty || text.startsWith('#')) continue;
    final depth = line.length - text.length;
    if (depth == 0) {
      inside = text.startsWith('services:');
      indent = null;
    } else if (inside) {
      indent ??= depth;
      if (depth != indent) continue;
      final m = RegExp(r'''^["']?([A-Za-z0-9._-]+)["']?\s*:''').firstMatch(text);
      if (m != null) names.add(m[1]!);
    }
  }
  return names;
}
