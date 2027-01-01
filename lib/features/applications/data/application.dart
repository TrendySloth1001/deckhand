import 'dart:convert';

import '../../../core/api/json.dart';
import 'compose.dart';
import 'domains.dart';

export '../../../core/api/json.dart' show Json, JsonRead;
export 'compose.dart' show ComposeService;
export 'domains.dart' show DomainPorts, splitDomains, withoutPort;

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
  Set<String> get noindexDomains => switch (decodedJson(json['noindex_domains'])) {
    final List l => {for (final d in l) '$d'},
    _ => const {},
  };

  late final ports = DomainPorts(json['domain_port_overrides']);

  late final List<ComposeService> composeServices = servicesWith(parseComposeDomains(json['docker_compose_domains']));

  /// The services of the Compose file with the domains of this application or of one of its previews.
  List<ComposeService> servicesWith(List<ComposeService> saved) =>
      composeServicesOf(json.str('docker_compose_raw'), saved);

  /// Every public address, also those of Compose services.
  List<String> get allDomains => isCompose ? [for (final s in composeServices) ...s.domains] : domains;

  /// Everything a settings form can show, by the name the API takes.
  late final Map<String, Object?> values = {
    for (final e in settings.entries) e.key: _plain(settings, e.key),
    for (final e in json.entries)
      if (e.key != 'settings') e.key: _plain(json, e.key),
    'custom_labels': readableLabels(json.str('custom_labels')),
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

/// Coolify sends labels that were written by hand in base64, and the ones it made itself as plain text.
String? readableLabels(String? labels) {
  if (labels == null || !RegExp(r'^[A-Za-z0-9+/]+={0,2}$').hasMatch(labels)) return labels;
  try {
    final text = utf8.decode(base64.decode(labels));
    // A short label can look like base64 by chance, but then it doesn't become readable text.
    return text.contains(RegExp(r'[\x00-\x08\x0E-\x1F\x7F]')) ? labels : text;
  } on FormatException {
    return labels;
  }
}
