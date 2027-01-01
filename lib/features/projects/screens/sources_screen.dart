import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../ui/ui.dart';
import '../data/git_sources.dart';
import '../widgets/source_fields.dart';
import 'source_screen.dart';

/// The GitHub, GitLab and Gitea apps that Coolify can read repositories with.
class SourcesScreen extends ConsumerWidget {
  const SourcesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void create() => _create(context, ref);
    return AppPage(
      title: 'Git sources',
      actions: [AppIconButton(LucideIcons.plus, label: 'New source', onPressed: create)],
      onRefresh: () => ref.refresh(gitSourcesProvider.future),
      children: [
        AsyncView(
          value: ref.watch(gitSourcesProvider),
          onRetry: () => ref.invalidate(gitSourcesProvider),
          isEmpty: (list) => list.isEmpty,
          empty: EmptyState(
            icon: LucideIcons.gitBranch,
            title: 'No git sources yet',
            text: 'Connect a GitHub or GitLab app to deploy private repositories.',
            action: AppButton(
              'New source',
              icon: LucideIcons.plus,
              kind: ButtonKind.primary,
              onPressed: () {
                create();
                return null;
              },
            ),
          ),
          data: (list) => AppGrid(
            minWidth: 420,
            children: [
              for (final p in GitProvider.values)
                if (list.any((s) => s.provider == p))
                  AppSection(
                    title: p.label,
                    padded: false,
                    child: AppRows(children: [for (final s in list.where((s) => s.provider == p)) _SourceRow(s)]),
                  ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final picked = await pickOption<GitProvider>(
      context,
      title: 'New source',
      options: [for (final p in GitProvider.values.where((p) => p.editable)) Option(p, '${p.label} App', icon: p.icon)],
    );
    if (picked == null || !context.mounted) return;
    final provider = picked.value;
    final repository = ref.read(gitSourcesRepositoryProvider);
    var keys = const <PrivateKeyItem>[];
    if (provider == GitProvider.github) {
      final ok = await runAction(context, () async => keys = await repository.privateKeys());
      if (!ok || !context.mounted) return;
    }
    final fields = sourceFields(provider, keys: keys, creating: true);
    await showFormSheet(
      context,
      title: 'New ${provider.label} App',
      subtitle: provider == GitProvider.github
          ? 'For an app that already exists on GitHub, with its private key saved in Coolify. The website can also make the app for you.'
          : 'Create an OAuth application in GitLab first. Then finish the connection on the website.',
      fields: [...fields.general, ...fields.connection],
      initial: {
        'html_url': provider == GitProvider.github ? 'https://github.com' : 'https://gitlab.com',
        'custom_user': 'git',
        'custom_port': 22,
      },
      saveLabel: 'Add source',
      changesOnly: false,
      onSave: (v) async {
        await repository.create(provider, v);
        if (context.mounted) ref.invalidate(gitSourcesProvider);
      },
    );
  }
}

class _SourceRow extends StatelessWidget {
  const _SourceRow(this.source);
  final GitSource source;

  @override
  Widget build(BuildContext context) => AppRow(
    title: source.name,
    leading: RowIcon(source.provider.icon),
    subtitle: Wrap(
      spacing: 10,
      children: [
        ?connectionBadge(source),
        Text(source.host, maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
    ),
    onTap: () => context.push('/more/sources/${source.provider.name}/${source.id}'),
  );
}
