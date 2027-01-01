import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/auth/session.dart';
import '../../../../ui/ui.dart';
import '../../data/application.dart';
import '../../data/save.dart';
import '../../widgets/settings_card.dart';

const _providers = {'github': 'GitHub', 'gitlab': 'GitLab', 'bitbucket': 'Bitbucket', 'gitea': 'Gitea'};

class WebhookSettings extends ConsumerWidget {
  const WebhookSettings(this.app, {super.key});
  final AppInfo app;

  static String _newSecret() {
    const letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final random = Random.secure();
    return [for (var i = 0; i < 40; i++) letters[random.nextInt(letters.length)]].join();
  }

  Future<void> _generate(BuildContext context, WidgetRef ref) async {
    final pick = await pickOption<String>(
      context,
      title: 'New secret for',
      options: [for (final p in _providers.entries) Option(p.key, p.value)],
    );
    if (pick == null || !context.mounted) return;
    final ok = await confirmAction(
      context,
      title: 'Make a new ${pick.label} secret?',
      text: 'The old secret stops working. Put the new one in the webhook settings at ${pick.label}.',
      button: 'Make secret',
    );
    if (ok == null || !context.mounted) return;
    await runAction(
      context,
      () => saveApplication(context, ref, app.uuid, {'manual_webhook_secret_${pick.value}': _newSecret()}),
      done: 'New ${pick.label} secret saved',
    );
  }

  static String? _check(Object? v) => v == null || '$v'.length >= 16 ? null : 'Use at least 16 characters.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final base = ref.watch(sessionProvider.select((s) => s.value?.active?.baseUrl)) ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppSection(
          title: 'Deploy webhook',
          subtitle: 'Send a POST request here with an API token to deploy.',
          padded: false,
          child: DetailRow('Deploy webhook URL', '$base/api/v1/deploy?uuid=${app.uuid}&force=false', copyable: true),
        ),
        const SizedBox(height: Gap.m),
        if (!app.isGit || app.hasGitApp && app.sourceModel != 'GitlabApp')
          AppSection(
            title: 'Manual Git webhooks',
            child: Text(
              app.isGit
                  ? 'This application uses a Git app, so Coolify sets up the webhooks itself.'
                  : 'These are only for applications that come from a Git repository.',
              style: context.t.dim,
            ),
          )
        else if (app.sourceModel == 'GitlabApp')
          AppSection(
            title: 'Manual Git webhooks',
            subtitle: 'Add this to the GitLab project under Settings, Webhooks.',
            padded: false,
            child: DetailRow('Webhook URL', '$base/webhooks/source/gitlab/events', copyable: true),
          )
        else ...[
          AppSection(
            title: 'Manual Git webhooks',
            subtitle: 'Add one of these at your Git host, with the secret below.',
            padded: false,
            child: AppRows(
              children: [
                for (final p in _providers.entries)
                  DetailRow(p.value, '$base/webhooks/source/${p.key}/events/manual', copyable: true),
              ],
            ),
          ),
          const SizedBox(height: Gap.m),
          SettingsCard(
            app,
            title: 'Webhook secrets',
            subtitle: 'An empty secret turns that webhook off.',
            extraActions: [AppButton('Generate', onPressed: () => _generate(context, ref))],
            fields: [
              for (final p in _providers.entries)
                FieldSpec(
                  'manual_webhook_secret_${p.key}',
                  p.value,
                  kind: FieldKind.secret,
                  emptyText: 'Off',
                  validate: _check,
                ),
            ],
          ),
        ],
      ],
    );
  }
}
