import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/auth/app_lock.dart';
import '../../../../ui/ui.dart';
import '../../data/application.dart';
import '../../data/repository.dart';
import '../../data/save.dart';
import '../../widgets/settings_card.dart';

class SourceSettings extends ConsumerWidget {
  const SourceSettings(this.app, {super.key});
  final AppInfo app;

  Future<void> _change(BuildContext context, WidgetRef ref, List<GitSource> sources, GitSource? now) async {
    final pick = await pickOption<GitSource>(
      context,
      title: 'Git source',
      selected: now,
      options: [for (final s in sources) Option(s, s.name)],
    );
    if (pick == null || pick.value == now || !context.mounted) return;
    final ok = await confirmAction(
      context,
      title: 'Change the Git source?',
      text: 'Coolify then clones the repository with ${pick.label}. It must have access to the repository.',
      button: 'Change',
    );
    if (ok == null || !context.mounted) return;
    await runAction(
      context,
      () => saveApplication(context, ref, app, {pick.value.field: pick.value.uuid}),
      done: 'Git source changed',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final json = app.json;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsCard(
          app,
          title: 'Repository',
          fields: const [
            FieldSpec('git_repository', 'Repository', required: true, copyable: true),
            FieldSpec('git_branch', 'Branch', required: true),
            FieldSpec('git_commit_sha', 'Commit SHA', hint: 'HEAD', help: 'HEAD always takes the newest commit.'),
          ],
        ),
        const SizedBox(height: Gap.m),
        if (app.usesDeployKey)
          const AppSection(
            title: 'Git source',
            padded: false,
            child: DetailRow('Access', 'A deploy key. To use another key, open this application on the website.'),
          )
        else
          AsyncView(
            value: ref.watch(gitSourcesProvider),
            onRetry: () => ref.invalidate(gitSourcesProvider),
            loading: const SkeletonList(rows: 1),
            data: (sources) {
              final now = sources.where((s) => s.model == app.sourceModel && s.id == app.sourceId).firstOrNull;
              return AppSection(
                title: 'Git source',
                padded: false,
                actions: [
                  if (sources.any((s) => s != now))
                    AppButton('Change', onPressed: () => _change(context, ref, sources, now)),
                ],
                child: DetailRow(
                  'Cloned with',
                  now?.name ?? (app.hasGitApp ? app.sourceModel : 'The repository address, without a Git app'),
                ),
              );
            },
          ),
        if (app.sourceModel == null && !app.usesDeployKey) ...[
          const SizedBox(height: Gap.m),
          SettingsCard(
            app,
            title: 'HTTPS credentials',
            subtitle: 'For a private repository on another Git host. The saved password is never shown.',
            fields: const [
              FieldSpec('git_https_username', 'Username'),
              FieldSpec(
                'git_https_password',
                'Password or token',
                kind: FieldKind.secret,
                emptyText: 'Never shown',
                help: 'Coolify never shows the saved one. Type a new one to replace it.',
              ),
            ],
            extraActions: [
              if (json.str('git_https_username') != null)
                AppButton('Remove', onPressed: () => _removeCredentials(context, ref)),
            ],
          ),
        ],
        const SizedBox(height: Gap.m),
        SettingsCard(
          app,
          title: 'Deployment',
          fields: [
            choice(
              'is_auto_deploy_enabled',
              'Auto deploy',
              on: 'Deploy on push (webhooks)',
              off: 'Manual deployments only',
            ),
            choice(
              'is_auto_cancel_queued_deployments_enabled',
              'Queued webhook deployments',
              on: 'Cancel when a newer push arrives',
              off: 'Deploy every push',
            ),
            choice(
              'is_auto_cancel_building_deployments_enabled',
              'Building webhook deployments',
              on: 'Stop the build when a newer push arrives',
              off: 'Let the build finish',
            ),
          ],
        ),
        const SizedBox(height: Gap.m),
        SettingsCard(
          app,
          title: 'Git',
          fields: [
            choice('is_git_submodules_enabled', 'Submodules', on: 'Clone submodules', off: 'Skip submodules'),
            const FieldSpec('is_git_lfs_enabled', 'Git LFS', kind: FieldKind.toggle),
            choice(
              'is_git_shallow_clone_enabled',
              'Clone depth',
              on: 'Shallow clone (latest commit only)',
              off: 'Full history',
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _removeCredentials(BuildContext context, WidgetRef ref) async {
    final ok = await confirmAction(
      context,
      title: 'Remove the credentials?',
      text: 'Coolify can then only clone the repository if it is public.',
      button: 'Remove',
      danger: true,
    );
    if (ok == null || !await ref.read(appLockProvider.notifier).confirm('Remove the credentials') || !context.mounted) {
      return;
    }
    await runAction(
      context,
      () => saveApplication(context, ref, app, {'git_https_password': null}),
      done: 'Credentials removed',
    );
  }
}
