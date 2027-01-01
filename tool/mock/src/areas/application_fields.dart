import 'dart:convert';

import '../core/api.dart';
import '../core/store.dart';

/// What `PATCH /applications/{uuid}` takes besides [applicationSettingFields].
const applicationFields = {
  'name',
  'description',
  'is_static',
  'is_spa',
  'is_auto_deploy_enabled',
  'is_force_https_enabled',
  'is_preview_deployments_enabled',
  'domains',
  'noindex_domains',
  'git_repository',
  'git_branch',
  'git_commit_sha',
  'git_https_username',
  'git_https_password',
  'docker_registry_image_name',
  'docker_registry_image_tag',
  'build_pack',
  'static_image',
  'install_command',
  'build_command',
  'start_command',
  'ports_exposes',
  'ports_mappings',
  'custom_network_aliases',
  'base_directory',
  'publish_directory',
  'health_check_enabled',
  'health_check_type',
  'health_check_command',
  'health_check_path',
  'health_check_port',
  'health_check_host',
  'health_check_method',
  'health_check_return_code',
  'health_check_scheme',
  'health_check_response_text',
  'health_check_interval',
  'health_check_timeout',
  'health_check_retries',
  'health_check_start_period',
  'limits_memory',
  'limits_memory_swap',
  'limits_memory_swappiness',
  'limits_memory_reservation',
  'limits_cpus',
  'limits_cpuset',
  'limits_cpu_shares',
  'custom_labels',
  'custom_docker_run_options',
  'post_deployment_command',
  'post_deployment_command_container',
  'pre_deployment_command',
  'pre_deployment_command_container',
  'watch_paths',
  'manual_webhook_secret_github',
  'manual_webhook_secret_gitlab',
  'manual_webhook_secret_bitbucket',
  'manual_webhook_secret_gitea',
  'dockerfile_location',
  'dockerfile_target_build',
  'docker_compose_location',
  'docker_compose_custom_start_command',
  'docker_compose_custom_build_command',
  'docker_compose_domains',
  'redirect',
  'instant_deploy',
  'use_build_server',
  'use_build_secrets',
  'custom_nginx_configuration',
  'is_http_basic_auth_enabled',
  'http_basic_auth_username',
  'http_basic_auth_password',
  'http_basic_auth_hash_algorithm',
  'http_basic_auth_bcrypt_cost',
  'http_basic_auth_argon2id_memory_cost',
  'http_basic_auth_argon2id_time_cost',
  'connect_to_docker_network',
  'force_domain_override',
  'is_container_label_escape_enabled',
  'is_preserve_repository_enabled',
  'preview_url_template',
  'max_restart_count',
  'github_app_uuid',
  'gitea_app_uuid',
  'dockerfile',
};

/// What only the create endpoints take.
const applicationCreateOnlyFields = {
  'project_uuid',
  'environment_name',
  'environment_uuid',
  'server_uuid',
  'destination_uuid',
  'type',
  'private_key_uuid',
  'docker_compose_raw',
  'autogenerate_domain',
  'tags',
};

/// Fields that Coolify stores in the settings of the application.
const applicationSettingFields = {
  'is_git_submodules_enabled',
  'is_git_lfs_enabled',
  'is_git_shallow_clone_enabled',
  'is_auto_cancel_queued_deployments_enabled',
  'is_auto_cancel_building_deployments_enabled',
  'disable_build_cache',
  'inject_build_args_to_dockerfile',
  'include_source_commit_in_build',
  'include_network_hosts_in_build',
  'is_env_sorting_enabled',
  'redact_all_env_values_in_logs',
  'include_coolify_default_variables',
  'is_pr_deployments_public_enabled',
  'stop_grace_period',
  'rolling_update_drain_seconds',
  'docker_images_to_keep',
  'is_gzip_enabled',
  'is_stripprefix_enabled',
  'is_permanent_redirect_enabled',
  'traefik_certificate_resolver',
  'is_container_label_readonly_enabled',
  'is_raw_compose_deployment_enabled',
  'is_log_drain_enabled',
  'is_gpu_enabled',
  'gpu_driver',
  'gpu_count',
  'gpu_device_ids',
  'gpu_options',
  'is_consistent_container_name_enabled',
  'custom_internal_name',
  'custom_container_name_prefix',
  'is_image_scan_enabled',
};

/// Fields of the request with another name or place in the database.
const _inSettings = {
  'is_static': 'is_static',
  'is_spa': 'is_spa',
  'is_auto_deploy_enabled': 'is_auto_deploy_enabled',
  'is_force_https_enabled': 'is_force_https_enabled',
  'is_preview_deployments_enabled': 'is_preview_deployments_enabled',
  'use_build_server': 'is_build_server_enabled',
  'use_build_secrets': 'use_build_secrets',
  'connect_to_docker_network': 'connect_to_docker_network',
  'is_container_label_escape_enabled': 'is_container_label_escape_enabled',
  'is_preserve_repository_enabled': 'is_preserve_repository_enabled',
};

/// Writes the fields of the request to the application and its settings.
void applyFields(Ctx c, Row app) {
  final settings = app['_settings']! as Row;
  for (final MapEntry(key: field, :value) in c.body.entries) {
    if (applicationSettingFields.contains(field)) {
      settings[field] = value;
    } else if (_inSettings[field] case final name?) {
      settings[name] = value;
    } else if (field == 'domains') {
      app['fqdn'] = '${value ?? ''}'.isEmpty ? null : value;
    } else if (field == 'docker_compose_domains') {
      // Coolify stores a JSON text with the services as keys.
      app[field] = value == null
          ? null
          : jsonEncode({
              for (final item in (value as List).cast<Row>())
                '${item['name']}': {'domain': item['domain'], 'redirect': ?item['redirect']},
            });
    } else if (app.containsKey(field)) {
      app[field] = value;
    }
  }
}
