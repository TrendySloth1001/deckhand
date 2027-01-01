import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../ui/ui.dart';
import '../data/application.dart';
import '../data/previews.dart';
import '../data/repository.dart';
import '../routes.dart';
import '../widgets/links.dart';
import '../widgets/settings_card.dart';

class PreviewsTab extends ConsumerWidget {
  const PreviewsTab(this.app, {super.key});
  final AppInfo app;

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(applicationRepositoryProvider);
    Queued? said;
    int? number;
    final ok = await showFormSheet(
      context,
      title: 'New preview',
      subtitle: app.isImage
          ? 'Runs another tag of the image next to the real one.'
          : 'Runs a pull request next to the real one.',
      saveLabel: 'Create',
      changesOnly: false,
      initial: {'instant_deploy': true, 'git_type': app.sourceGitType},
      fields: [
        FieldSpec(
          'pull_request_id',
          app.isImage ? 'Preview number' : 'Pull request number',
          kind: FieldKind.number,
          required: true,
          help: app.isImage ? 'Any whole number. It is used in the domain and the container name.' : null,
          validate: (v) => v is int && v > 0 ? null : 'Enter a whole number above 0.',
        ),
        if (app.isImage)
          const FieldSpec('docker_tag', 'Docker tag', required: true, hint: 'pr_1234')
        else ...[
          if (app.sourceGitType == null)
            const FieldSpec(
              'git_type',
              'Git host',
              kind: FieldKind.select,
              required: true,
              options: [
                Option('github', 'GitHub'),
                Option('gitlab', 'GitLab'),
                Option('gitea', 'Gitea'),
                Option('bitbucket', 'Bitbucket'),
              ],
            ),
          FieldSpec(
            'commit',
            'Commit',
            help: app.sourceGitType == null
                ? 'Empty means the newest one. Bitbucket needs it.'
                : 'Empty means the newest one.',
          ),
          FieldSpec(
            'pull_request_html_url',
            'Link to the pull request',
            hint: 'https://',
            validate: (v) => v == null || isWebLink('$v') ? null : 'Start with https://',
          ),
        ],
        const FieldSpec('instant_deploy', 'Deploy now', kind: FieldKind.toggle),
      ],
      onSave: (v) async {
        number = v['pull_request_id'] as int?;
        said = await repo.savePreview(app.uuid, {
          for (final e in v.entries)
            if (e.value != null) e.key: e.value,
        });
      },
    );
    if (!ok || !context.mounted) return;
    ref.invalidate(previewsProvider(app.uuid));
    toast(context, said?.message ?? 'Preview created', tone: Tone.success);
    if (number != null) context.push(applicationPreviewRoute(app.uuid, number!));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppSection(
        title: 'Preview deployments',
        padded: false,
        actions: [AppButton('New', icon: LucideIcons.plus, onPressed: () => _create(context, ref))],
        child: AsyncView(
          value: ref.watch(previewsProvider(app.uuid)),
          onRetry: () => ref.invalidate(previewsProvider(app.uuid)),
          loading: const Padding(padding: EdgeInsets.all(Gap.m), child: Skeleton()),
          isEmpty: (l) => l.isEmpty,
          empty: EmptyState(
            icon: LucideIcons.gitPullRequest,
            title: 'No preview deployments',
            text: app.isImage ? 'Press New to run another tag.' : 'Press New to try out a pull request.',
          ),
          data: (list) => AppRows(
            children: [
              for (final p in list)
                AppRow(
                  title: 'Preview #${p.pr}',
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.domains.firstOrNull ?? (p.dockerTag == null ? timeAgo(p.createdAt) : 'Tag ${p.dockerTag}'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      StatusBadge(p.status, small: true),
                    ],
                  ),
                  onTap: () => context.push(applicationPreviewRoute(app.uuid, p.pr)),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: Gap.m),
      SettingsCard(
        app,
        title: 'Preview settings',
        fields: [
          const FieldSpec(
            'is_preview_deployments_enabled',
            'Preview deployments',
            kind: FieldKind.toggle,
            help: 'Makes a preview for each pull request by itself.',
          ),
          choice(
            'is_pr_deployments_public_enabled',
            'Who can start one',
            on: 'Public (fork PRs allowed)',
            off: 'Repository members only',
            help: 'If public, anyone who opens a pull request can run code on your server.',
          ),
          const FieldSpec(
            'preview_url_template',
            'URL template',
            required: true,
            help: '{{pr_id}} is the number and {{domain}} is the domain of the application. {{random}} also works.',
          ),
        ],
      ),
    ],
  );
}
