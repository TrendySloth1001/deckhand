import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../../ui/ui.dart';
import 'email.dart';
import 'fields.dart';

/// Where a team's notifications go, in the website's order.
enum NotificationChannel {
  email('Email', LucideIcons.mail, 'Send team notifications by email.'),
  discord('Discord', LucideIcons.messageCircle, 'Send to a Discord channel through an incoming webhook.'),
  telegram('Telegram', LucideIcons.send, 'Send through a Telegram bot to a chat.'),
  slack('Slack', LucideIcons.hash, 'Send to Slack through an incoming webhook.'),
  pushover('Pushover', LucideIcons.smartphone, 'Send through your Pushover application.'),
  webhook('Webhook', LucideIcons.webhook, 'Send JSON events to your own address.');

  const NotificationChannel(this.label, this.icon, this.help);
  final String label;
  final IconData icon;
  final String help;

  String get api => '/notifications/$name';
  String get route => '/more/notifications/$name';
}

@immutable
class NotificationEvent {
  const NotificationEvent(this.id, this.label, {this.help});
  final String id;
  final String label;
  final String? help;

  String key(NotificationChannel channel) => '${id}_${channel.name}_notifications';
  String get topicKey => 'telegram_notifications_${id}_thread_id';
}

const notificationEvents = <String, List<NotificationEvent>>{
  'Deployments': [
    NotificationEvent('deployment_success', 'Deployment success'),
    NotificationEvent('deployment_failure', 'Deployment failure'),
  ],
  'Resources': [
    NotificationEvent(
      'status_change',
      'Resource status changes',
      help: 'A resource stops unexpectedly, or Coolify restarts it. Stopping it yourself sends nothing.',
    ),
    NotificationEvent(
      'restart_limit_reached',
      'Restart limit reached',
      help: 'A resource is stopped after too many restarts.',
    ),
    NotificationEvent(
      'image_vulnerabilities',
      'Image vulnerabilities',
      help: 'A daily summary of new ones with a fix, and an alert for known exploited ones.',
    ),
  ],
  'Backups': [
    NotificationEvent('backup_success', 'Backup success'),
    NotificationEvent('backup_failure', 'Backup failure'),
  ],
  'Scheduled tasks': [
    NotificationEvent('scheduled_task_success', 'Scheduled task success'),
    NotificationEvent('scheduled_task_failure', 'Scheduled task failure'),
  ],
  'Servers': [
    NotificationEvent('docker_cleanup_success', 'Docker cleanup success'),
    NotificationEvent('docker_cleanup_failure', 'Docker cleanup failure'),
    NotificationEvent('server_disk_usage', 'Disk usage warning'),
    NotificationEvent('server_reachable', 'Server reachable'),
    NotificationEvent('server_unreachable', 'Server unreachable'),
    NotificationEvent('server_patch', 'Server patching'),
    NotificationEvent('traefik_outdated', 'Traefik proxy outdated'),
  ],
};

const _commitDetails = 'deployment_commit_details_email_notifications';

/// One channel's settings. Fields an older Coolify doesn't send are left out, because it would refuse them.
class ChannelSettings {
  const ChannelSettings(this.channel, this.json);
  final NotificationChannel channel;
  final Json json;

  bool get _email => channel == NotificationChannel.email;
  bool get _usesInstance => json.boolean('use_instance_email_settings') == true;

  bool get enabled =>
      _email ? _usesInstance || providerLabel(json) != 'Off' : json.boolean('${channel.name}_enabled') == true;

  String get statusText => switch (enabled) {
    false => 'Off',
    true when !_email => 'On',
    true => _usesInstance ? 'System-wide' : providerLabel(json),
  };

  bool isOn(NotificationEvent e) => json.boolean(e.key(channel)) == true;
  Iterable<NotificationEvent> get knownEvents =>
      notificationEvents.values.expand((g) => g).where((e) => json.containsKey(e.key(channel)));

  bool get hidesSecrets => _secrets.keys.any((k) => !json.containsKey(k));

  Map<String, String> get _secrets => switch (channel) {
    NotificationChannel.email => const {'smtp_password': 'Password', 'resend_api_key': 'Resend API key'},
    NotificationChannel.telegram => const {'telegram_token': 'Bot API token', 'telegram_chat_id': 'Chat ID'},
    NotificationChannel.pushover => const {'pushover_user_key': 'User key', 'pushover_api_token': 'API token'},
    NotificationChannel.webhook => const {'webhook_url': 'Webhook URL'},
    _ => {'${channel.name}_webhook_url': 'Webhook URL'},
  };

  static const _help = {
    'discord_webhook_url': 'Create an incoming webhook in your Discord server settings.',
    'slack_webhook_url': 'Create an incoming webhook in your Slack app settings.',
    'telegram_token': 'Create a bot with BotFather to get this token.',
    'telegram_chat_id': 'Add the bot to your chat, then enter the ID of that chat.',
    'pushover_user_key': 'Find this in the Pushover dashboard.',
    'pushover_api_token': 'Create an application in Pushover to get this token.',
    'webhook_url': 'Coolify sends POST requests to this HTTP or HTTPS address.',
  };

  List<FieldSpec> get fields => _email
      ? emailFields(json, team: true)
      : [
          FieldSpec('${channel.name}_enabled', 'Enabled', kind: FieldKind.toggle),
          for (final MapEntry(:key, value: label) in _secrets.entries) secretField(json, key, label, help: _help[key]),
          if (channel == NotificationChannel.discord)
            const FieldSpec(
              'discord_ping_enabled',
              'Mention @here',
              kind: FieldKind.toggle,
              help: 'When something critical happens.',
            ),
        ];

  Map<String, Object?> get values => _email
      ? emailValues(json)
      : {for (final f in fields) f.key: f.kind == FieldKind.toggle ? json.boolean(f.key) : json[f.key]};

  Map<String, Object?> toApi(Map<String, Object?> changes) {
    if (_email) return emailChanges(json, changes);
    if ((changes['${channel.name}_enabled'] ?? enabled) == true) {
      requireFilled(json, changes, _secrets, turningOn: !enabled);
    }
    return changes;
  }

  List<FieldSpec> get eventFields => [
    for (final e in knownEvents) FieldSpec(e.key(channel), e.label, kind: FieldKind.toggle, help: e.help),
    if (_email && json.containsKey(_commitDetails))
      const FieldSpec(
        _commitDetails,
        'Commit details in deployment emails',
        kind: FieldKind.toggle,
        help: 'Adds the commit, branch and commit message.',
      ),
  ];

  /// A Telegram group can sort messages into topics. Only events that are on can have one.
  List<FieldSpec> get topicFields => [
    if (channel == NotificationChannel.telegram)
      for (final e in knownEvents.where(isOn))
        FieldSpec(
          e.topicKey,
          e.label,
          hint: 'Topic ID',
          emptyText: json.containsKey(e.topicKey) ? 'Main chat' : 'Hidden from this token',
        ),
  ];
}

class NotificationsRepository {
  const NotificationsRepository(this._api);
  final ApiClient _api;

  Future<ChannelSettings> get(NotificationChannel channel) async =>
      ChannelSettings(channel, await _api.getObject(channel.api));
  Future<void> update(NotificationChannel channel, Map<String, Object?> changes) =>
      _api.patch(channel.api, body: changes);
}

final notificationsRepositoryProvider = Provider((ref) => NotificationsRepository(ref.watch(apiProvider)));
final channelProvider = FutureProvider.autoDispose.family<ChannelSettings, NotificationChannel>(
  (ref, channel) => ref.watch(notificationsRepositoryProvider).get(channel),
);
final channelsProvider = FutureProvider.autoDispose((ref) {
  final repository = ref.watch(notificationsRepositoryProvider);
  return Future.wait([for (final c in NotificationChannel.values) repository.get(c)]);
});
