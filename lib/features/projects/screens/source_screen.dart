import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../data/git_sources.dart';
import '../widgets/choice_list.dart';
import '../widgets/details_sections.dart';
import '../widgets/source_fields.dart';

Widget? connectionBadge(GitSource source) => switch (source.connected) {
  true => StatusBadge.text('Connected', Tone.success, small: true),
  false => StatusBadge.text('Not connected', Tone.warning, small: true),
  null => null,
};

/// One git source: its settings, and for GitHub the repositories it can read.
class SourceScreen extends ConsumerStatefulWidget {
  const SourceScreen({super.key, required this.provider, required this.id});
  final GitProvider provider;
  final int id;

  @override
  ConsumerState<SourceScreen> createState() => _SourceScreenState();
}

class _SourceScreenState extends ConsumerState<SourceScreen> {
  String _tab = 'settings';

  @override
  Widget build(BuildContext context) {
    // Coolify has no route for a single source, so it comes from the list.
    final value = ref.watch(gitSourcesProvider);
    final source = value.value?.where((s) => s.provider == widget.provider && s.id == widget.id).firstOrNull;
    return AppPage(
      title: source?.name ?? '${widget.provider.label} App',
      subtitle: Text('${widget.provider.label} App'),
      tabs: widget.provider == GitProvider.github
          ? AppTabs(
              tabs: const [AppTab('settings', 'Settings'), AppTab('repositories', 'Repositories')],
              selected: _tab,
              onSelect: (t) => setState(() => _tab = t),
            )
          : null,
      onRefresh: () {
        if (_tab == 'repositories') return ref.refresh(repositoriesProvider(widget.id).future);
        return ref.refresh(gitSourcesProvider.future);
      },
      children: [
        AsyncView(
          value: value,
          onRetry: () => ref.invalidate(gitSourcesProvider),
          data: (_) => source == null
              ? const EmptyState(icon: LucideIcons.searchX, title: 'This source is not here')
              : _tab == 'repositories'
              ? _Repositories(source)
              : _Settings(source),
        ),
      ],
    );
  }
}

class _Settings extends ConsumerWidget {
  const _Settings(this.source);
  final GitSource source;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = source.provider;
    final usesKey = provider == GitProvider.github;
    final keys = usesKey
        ? ref.watch(privateKeyItemsProvider).value ?? const <PrivateKeyItem>[]
        : const <PrivateKeyItem>[];
    final fields = sourceFields(provider, keys: keys, secretsHidden: !source.values.containsKey('client_secret'));
    final values = sourceValues(source, keys);
    final repository = ref.read(gitSourcesRepositoryProvider);
    final save = provider.editable
        ? (Map<String, Object?> changes) async {
            await repository.update(source, changes);
            if (context.mounted) ref.invalidate(gitSourcesProvider);
          }
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!provider.editable) ...[
          const Callout(
            "Coolify's API can only show Gitea and Forgejo apps. Change or delete this one on the website.",
          ),
          const SizedBox(height: Gap.m),
        ] else if (source.connected == false) ...[
          const Callout('This app is not connected yet. Finish the connection on the website.', tone: Tone.warning),
          const SizedBox(height: Gap.m),
        ],
        AppGrid(
          minWidth: 420,
          children: [
            EditableSection(title: 'General', fields: fields.general, values: values, onSave: save),
            EditableSection(title: 'Connection', fields: fields.connection, values: values, onSave: save),
          ],
        ),
        if (provider.editable) ...[
          const SizedBox(height: Gap.m),
          DeleteZone(
            what: 'source',
            name: source.name,
            text: 'Works only when no application uses it. This cannot be undone.',
            warning:
                'Coolify can no longer read repositories through this app. The app itself stays on ${provider.label}.',
            onDelete: () => repository.delete(source),
            onDeleted: () {
              if (!context.mounted) return;
              ref.invalidate(gitSourcesProvider);
              context.canPop() ? context.pop() : context.go(Routes.settings('sources'));
            },
          ),
        ],
      ],
    );
  }
}

class _Repositories extends ConsumerWidget {
  const _Repositories(this.source);
  final GitSource source;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncView(
    value: ref.watch(repositoriesProvider(source.id)),
    onRetry: () => ref.invalidate(repositoriesProvider(source.id)),
    isEmpty: (list) => list.isEmpty,
    empty: const EmptyState(
      icon: LucideIcons.searchX,
      title: 'No repositories',
      text: 'Give the app access to a repository on GitHub first.',
    ),
    data: (list) => ChoiceList(
      title: 'Repositories',
      subtitle: 'What this app can read. Tap one to see its branches.',
      hint: 'Search repositories',
      choices: [
        for (final r in list)
          Choice(
            r.fullName,
            () => showAppSheet<void>(context, builder: (_) => _Branches(source, r)),
            help: r.description,
            tag: r.private ? 'Private' : null,
          ),
      ],
    ),
  );
}

class _Branches extends ConsumerWidget {
  const _Branches(this.source, this.repository);
  final GitSource source;
  final GitRepository repository;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (githubApp: source.id, owner: repository.owner, repository: repository.name);
    return SheetBody(
      title: 'Branches',
      subtitle: repository.fullName,
      child: AsyncView(
        value: ref.watch(branchesProvider(key)),
        onRetry: () => ref.invalidate(branchesProvider(key)),
        loading: const SkeletonList(rows: 3),
        isEmpty: (list) => list.isEmpty,
        empty: const EmptyState(icon: LucideIcons.gitBranch, title: 'No branches yet'),
        data: (branches) => AppRows(
          children: [
            for (final b in branches)
              AppRow(title: b, trailing: b == repository.defaultBranch ? const AppTag('Default') : null),
          ],
        ),
      ),
    );
  }
}
