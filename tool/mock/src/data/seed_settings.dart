import '../core/store.dart';
import 'factories.dart';

/// Keys, storages, sources, tokens, notifications and members.
void seedSettings(Store s) {
  Row member(int id, String name, String email, {bool twoFactor = false}) => {
    'id': id,
    'name': name,
    'email': email,
    'email_verified_at': stamp(DateTime.utc(2026, 1, 5, 9, 5)),
    'created_at': stamp(DateTime.utc(2026, 1, 5, 9)),
    'updated_at': stamp(DateTime.utc(2026, 10, 1, 8)),
    'marketing_emails': false,
    'two_factor_confirmed_at': twoFactor ? stamp(DateTime.utc(2026, 1, 6, 9)) : null,
    'force_password_reset': false,
  };
  s.members.addAll([
    member(0, 'Example Owner', 'owner@example.com', twoFactor: true),
    member(1, 'Example Admin', 'admin@example.com', twoFactor: true),
    member(2, 'Example Member', 'member@example.com'),
  ]);

  Row key(String uuid, String name, String type, int? bits, {bool git = false}) => {
    ...s.base(uid(uuid)),
    'name': name,
    'description': 'Made-up key of the pretend server',
    'private_key': fakeKey(name),
    'public_key': 'ssh-$type FAKEPUBLICKEY$uuid fake@example.com',
    'fingerprint': 'SHA256:FAKE$uuid',
    'key_type': type,
    'key_bits': bits,
    'is_weak': type == 'rsa' && (bits ?? 0) < 3072,
    'is_git_related': git,
    'team_id': s.team['id'],
  };
  s.keys.addAll([
    key('keymain', 'apps-main key', 'ed25519', 256),
    key('keyedge', 'edge-two key', 'rsa', 2048),
    key('keyunused', 'Old laptop', 'ecdsa', 256),
    key('keygithub', 'example-deployer app key', 'rsa', 4096, git: true),
  ]);

  Row storage(String uuid, String name, {bool usable = true}) => {
    ...s.base(uid(uuid)),
    'type': 's3',
    'name': name,
    'description': null,
    'endpoint': 'https://s3.example.com',
    'bucket': name.toLowerCase().replaceAll(' ', '-'),
    'region': 'eu-example-1',
    'key': 'FAKE-access-key',
    'secret': 'FAKE-secret-key',
    'use_path_style_endpoint': true,
    'skip_tls_verification': false,
    'private_key_uuid': null,
    'sftp_host_key': null,
    'is_usable': usable,
    'unusable_email_sent': !usable,
    'team_id': s.team['id'],
  };
  s.s3Storages.addAll([
    storage('storagebackups', 'Example backups'),
    storage('storagearchive', 'Old archive', usable: false),
  ]);

  s.githubApps.addAll([
    {
      ...s.base(uid('githubpublic')),
      'id': 0,
      'name': 'Public GitHub',
      'organization': null,
      'api_url': 'https://api.github.example.com',
      'html_url': 'https://github.example.com',
      'custom_user': 'git',
      'custom_port': 22,
      'app_id': null,
      'installation_id': null,
      'client_id': null,
      'client_secret': null,
      'webhook_secret': null,
      'private_key_id': null,
      'is_system_wide': false,
      'is_public': true,
      'team_id': s.team['id'],
      'type': 'github',
    },
    {
      ...s.base(uid('githubapp')),
      'id': 2,
      'name': 'example-deployer',
      'organization': 'acme-example',
      'api_url': 'https://api.github.example.com',
      'html_url': 'https://github.example.com',
      'custom_user': 'git',
      'custom_port': 22,
      'app_id': 100200,
      'installation_id': 300400,
      'client_id': 'FAKE-client-id',
      'client_secret': 'FAKE-client-secret',
      'webhook_secret': 'FAKE-webhook-secret',
      'private_key_id': s.keys[3]['id'],
      'is_system_wide': false,
      'is_public': false,
      'team_id': s.team['id'],
      'type': 'github',
    },
  ]);
  s.gitlabApps.add({
    ...s.base(uid('gitlabapp')),
    'id': 1,
    'name': 'Example GitLab',
    'api_url': 'https://gitlab.example.com/api/v4',
    'html_url': 'https://gitlab.example.com',
    'custom_user': 'git',
    'custom_port': 22,
    'group_name': 'acme-example',
    'client_id': 'FAKE-gitlab-client',
    'client_secret': 'FAKE-gitlab-secret',
    'webhook_token': 'FAKE-gitlab-webhook',
    'access_token': 'FAKE-gitlab-access',
    'refresh_token': 'FAKE-gitlab-refresh',
    'redirect_uri': 'https://coolify.example.com/webhooks/source/gitlab/redirect',
    'is_system_wide': false,
    'is_public': false,
    'team_id': s.team['id'],
  });
  s.giteaApps.add({
    ...s.base(uid('giteaapp')),
    'id': 1,
    'name': 'Example Gitea',
    'organization': null,
    'api_url': 'https://gitea.example.com/api/v1',
    'html_url': 'https://gitea.example.com',
    'custom_user': 'git',
    'custom_port': 22,
    'client_id': 'FAKE-gitea-client',
    'client_secret': 'FAKE-gitea-secret',
    'access_token': 'FAKE-gitea-access',
    'refresh_token': 'FAKE-gitea-refresh',
    'webhook_secret': 'FAKE-gitea-webhook',
    'redirect_uri': 'https://coolify.example.com/webhooks/source/gitea/redirect',
    'is_system_wide': false,
    'is_public': false,
    'team_id': s.team['id'],
  });

  for (final provider in ['hetzner', 'digitalocean', 'vultr', 'hostinger']) {
    s.cloudTokens.add({
      ...s.base(uid('cloudtoken$provider')),
      'name': 'Example $provider token',
      'provider': provider,
      'token': 'FAKE-$provider-token',
      'team_id': s.team['id'],
      'servers_count': 0,
    });
  }
  s.cloudInitScripts.add({
    ...s.base(uid('cloudinitbasic')),
    'name': 'Basic setup',
    'script': '#cloud-config\npackage_update: true\npackages:\n  - htop\n',
    'team_id': s.team['id'],
  });

  Row token(String uuid, String name, String provider, Row metadata) => {
    ...s.base(uid(uuid)),
    'name': name,
    'provider': provider,
    'token': 'FAKE-$provider-token',
    'capabilities': provider == 'cloudflare' ? ['dns'] : ['secrets'],
    'metadata': metadata,
  };
  s.integrationTokens.addAll([
    token('integrationdns', 'Example DNS', 'cloudflare', {
      'automatic_dns': true,
      'proxied_dns': false,
      'zones_synced_at': isoStamp(DateTime.now().subtract(const Duration(hours: 5))),
    }),
    token('integrationsecrets', 'Example secrets', 'doppler', {}),
  ]);
  s.dnsZones.addAll([
    {'zone': 'example.com', 'account_name': 'Example account', '_token': s.integrationTokens.first},
    {'zone': 'internal.example.com', 'account_name': 'Example account', '_token': s.integrationTokens.first},
  ]);

  for (final channel in notificationChannels) {
    s.notifications[channel] = _notification(s, channel);
  }
  s.emailSettings.addAll({
    'smtp_enabled': true,
    'smtp_from_address': 'coolify@example.com',
    'smtp_from_name': 'Coolify',
    'notification_from_address': null,
    'notification_from_name': null,
    'smtp_host': 'smtp.example.com',
    'smtp_port': 587,
    'smtp_encryption': 'starttls',
    'smtp_username': 'coolify',
    'smtp_password': 'FAKE-smtp-password',
    'smtp_timeout': null,
    'smtp_ehlo_domain': null,
    'resend_enabled': false,
    'resend_api_key': null,
    'resend_from_address': null,
    'resend_from_name': null,
  });

  for (final (name, uuid) in [
    ('production', 'tagproduction'),
    ('web', 'tagweb'),
    ('nightly', 'tagnightly'),
    ('unused', 'tagunused'),
  ]) {
    s.tags.add(newTag(s, name, uuid: uid(uuid)));
  }
}

String fakeKey(String name) =>
    '-----BEGIN FAKE KEY-----\n'
    'FAKE FAKE FAKE this is not a key, it is made-up text for $name\n'
    '-----END FAKE KEY-----\n';

const notificationChannels = ['email', 'discord', 'slack', 'telegram', 'pushover', 'webhook'];

const notificationEvents = [
  'deployment_success',
  'deployment_failure',
  'status_change',
  'restart_limit_reached',
  'backup_success',
  'backup_failure',
  'scheduled_task_success',
  'scheduled_task_failure',
  'docker_cleanup_success',
  'docker_cleanup_failure',
  'server_disk_usage',
  'server_reachable',
  'server_unreachable',
  'server_patch',
  'traefik_outdated',
  'image_vulnerabilities',
];

Row _notification(Store s, String channel) => {
  'id': s.nextId(),
  'team_id': s.team['id'],
  ...switch (channel) {
    'email' => {
      'smtp_enabled': false,
      'smtp_from_address': null,
      'smtp_from_name': null,
      'smtp_recipients': null,
      'smtp_host': null,
      'smtp_port': null,
      'smtp_encryption': null,
      'smtp_username': null,
      'smtp_password': null,
      'smtp_timeout': null,
      'smtp_ehlo_domain': null,
      'resend_enabled': false,
      'resend_api_key': null,
      'resend_from_address': null,
      'resend_from_name': null,
      'use_instance_email_settings': true,
      'deployment_commit_details_email_notifications': false,
    },
    'discord' => {
      'discord_enabled': true,
      'discord_webhook_url': 'https://hooks.example.com/discord/FAKE',
      'discord_ping_enabled': true,
    },
    'slack' => {'slack_enabled': false, 'slack_webhook_url': null},
    'telegram' => {
      'telegram_enabled': true,
      'telegram_token': 'FAKE-telegram-token',
      'telegram_chat_id': '-100000000',
      for (final event in notificationEvents) 'telegram_notifications_${event}_thread_id': null,
    },
    'pushover' => {'pushover_enabled': false, 'pushover_user_key': null, 'pushover_api_token': null},
    _ => {'webhook_enabled': false, 'webhook_url': null},
  },
  for (final event in notificationEvents)
    '${event}_${channel}_notifications':
        event.endsWith('failure') ||
        const {
          'restart_limit_reached',
          'server_disk_usage',
          'server_unreachable',
          'server_patch',
          'traefik_outdated',
        }.contains(event),
};

/// Hidden without `read:sensitive`.
const notificationSecrets = [
  'smtp_password',
  'resend_api_key',
  'discord_webhook_url',
  'slack_webhook_url',
  'telegram_token',
  'pushover_user_key',
  'pushover_api_token',
  'webhook_url',
];
