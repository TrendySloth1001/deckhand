import 'package:deckhand/ui/ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/mock/mock_coolify.dart';
import '../../support/app.dart';
import 'support.dart';

void main() {
  appTest('lists every channel and opens one', (tester) async {
    await start(tester, '/more/notifications');
    for (final name in ['Email', 'Discord', 'Telegram', 'Slack', 'Pushover', 'Webhook']) {
      expect(find.text(name), findsOneWidget);
    }
    await tap(tester, find.text('Discord'));
    expect(find.text('Discord notifications'), findsOneWidget);
  });

  appTest('secrets are hidden until asked for', (tester) async {
    await start(tester, '/more/notifications/discord');
    expect(find.textContaining('hooks.example.com'), findsNothing);
    await tap(tester, find.byTooltip('Show Webhook URL'));
    expect(find.textContaining('hooks.example.com'), findsOneWidget);
  });

  appTest('a channel is set up, and needs its address first', (tester) async {
    final (_, mock) = await start(tester, '/more/notifications/slack');
    expect(find.byType(AppTextField), findsNothing);
    await tap(tester, inSection('Slack', button('Edit')));
    await tap(tester, find.widgetWithText(AppSwitchRow, 'Enabled'));
    await tap(tester, button('Save'));
    expect(find.text('Webhook URL is needed.'), findsOneWidget);
    await type(tester, 'Webhook URL', 'https://hooks.example.com/slack/FAKE');
    await tap(tester, button('Save'));
    final saved = await call(tester, mock, '/notifications/slack') as Map;
    expect(saved['slack_enabled'], true);
    expect(saved['slack_webhook_url'], 'https://hooks.example.com/slack/FAKE');
    expect(find.byType(AppTextField), findsNothing);
  });

  appTest('Coolify refusing a value shows under the field', (tester) async {
    await start(tester, '/more/notifications/discord');
    await tap(tester, inSection('Discord', button('Edit')));
    await type(tester, 'Webhook URL', 'not an address');
    await tap(tester, button('Save'));
    expect(find.textContaining('must be a valid URL'), findsOneWidget);
    expect(button('Save'), findsOneWidget);
  });

  appTest('events are a list of on and off, and change together', (tester) async {
    final (_, mock) = await start(tester, '/more/notifications/webhook');
    final before = await call(tester, mock, '/notifications/webhook') as Map;
    expect(before['backup_success_webhook_notifications'], false);
    await tap(tester, inSection('Notification events', button('Edit')));
    await tap(tester, find.widgetWithText(AppSwitchRow, 'Backup success'));
    await tap(tester, button('Save'));
    final after = await call(tester, mock, '/notifications/webhook') as Map;
    expect(
      {...after}..remove('backup_success_webhook_notifications'),
      {...before}..remove('backup_success_webhook_notifications'),
    );
    expect(after['backup_success_webhook_notifications'], true);
  });

  appTest('a Telegram event gets a topic', (tester) async {
    final (_, mock) = await start(tester, '/more/notifications/telegram');
    await tap(tester, inSection('Forum topics', button('Edit')));
    await type(tester, 'Backup failure', '42');
    await tap(tester, button('Save'));
    final saved = await call(tester, mock, '/notifications/telegram') as Map;
    expect(saved['telegram_notifications_backup_failure_thread_id'], '42');
  });

  appTest('team email moves from system-wide settings to Resend', (tester) async {
    final (_, mock) = await start(tester, '/more/notifications/email');
    expect(find.text('Email provider'), findsNothing);
    await tap(tester, inSection('Notification events', button('Edit')));
    await tap(tester, find.widgetWithText(AppSwitchRow, 'Commit details in deployment emails'));
    await tap(tester, button('Save'));
    await tap(tester, button('Edit').first);
    await tap(tester, find.text('Use system-wide settings').last);
    await tap(tester, find.text('Use team email settings'));
    await tap(tester, find.text('None').last);
    await tap(tester, find.text('Resend'));
    await tap(tester, button('Save'));
    expect(find.text('Resend API key is needed.'), findsOneWidget);
    await type(tester, 'Resend API key', 'FAKE-key');
    await type(tester, 'From name', 'Example');
    await type(tester, 'From address', 'alerts@example.com');
    await tap(tester, button('Save'));
    final saved = await call(tester, mock, '/notifications/email') as Map;
    expect(saved['use_instance_email_settings'], false);
    expect(saved['resend_enabled'], true);
    expect(saved['smtp_enabled'], false);
    expect(saved['resend_api_key'], 'FAKE-key');
    expect(saved['deployment_commit_details_email_notifications'], true);
  });

  appTest('a token without secrets explains what is missing, and keeps what it cannot see', (tester) async {
    final (_, mock) = await start(tester, '/more/notifications/discord', token: MockCoolify.deployToken);
    expect(find.textContaining("can't see secret values"), findsOneWidget);
    expect(find.text('Hidden from this token'), findsOneWidget);
    await tap(tester, inSection('Discord', button('Edit')));
    await tap(tester, find.widgetWithText(AppSwitchRow, 'Mention @here'));
    await tap(tester, button('Save'));
    final saved = await call(tester, mock, '/notifications/discord') as Map;
    expect(saved['discord_ping_enabled'], false);
    expect(saved['discord_webhook_url'], 'https://hooks.example.com/discord/FAKE');
  });

  appTest('a read-only token is refused in the form', (tester) async {
    await start(tester, '/more/notifications/discord', token: MockCoolify.readToken);
    await tap(tester, inSection('Discord', button('Edit')));
    await tap(tester, find.widgetWithText(AppSwitchRow, 'Mention @here'));
    await tap(tester, button('Save'));
    expect(find.byType(Callout), findsWidgets);
    expect(button('Save'), findsOneWidget);
  });

  appTest('sending a test opens the website', (tester) async {
    final links = catchLinks(tester);
    final (_, mock) = await start(tester, '/more/notifications/slack');
    await tap(tester, button('Send a test'));
    expect(links, ['${mock.url}/notifications/slack']);
  });

  appTest('a failed load offers to try again', (tester) async {
    final (_, mock) = await start(tester, '/more');
    await tester.runAsync(mock.stop);
    await tap(tester, find.text('Notifications'));
    await settle(tester);
    expect(button('Try again'), findsOneWidget);
  });
}
