import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/git_sources.dart';
import '../data/new_resource.dart';
import 'choice_list.dart';

/// `uptime-kuma` as `Uptime Kuma`.
String serviceName(String type) => type
    .split(RegExp('[-_]'))
    .where((w) => w.isNotEmpty)
    .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
    .join(' ');

class TypeStep extends StatefulWidget {
  const TypeStep({super.key, required this.onChosen});
  final ValueChanged<NewType> onChosen;

  @override
  State<TypeStep> createState() => _TypeStepState();
}

class _TypeStepState extends State<TypeStep> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    bool isDatabase(NewType t) => t.kind == ResourceKind.database;
    final groups = [
      ('Applications', NewType.values.where((t) => !isDatabase(t) && t != NewType.oneClick)),
      ('Databases', NewType.values.where(isDatabase)),
      // Always shown: the service names are only known once a server is chosen.
      ('Services', const [NewType.oneClick]),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchField(hint: 'Search resources', onChanged: (v) => setState(() => _query = v)),
        for (final (title, types) in groups)
          if (types.where((t) => t == NewType.oneClick || t.label.toLowerCase().contains(q)).toList() case final shown
              when shown.isNotEmpty) ...[
            const SizedBox(height: Gap.m),
            ChoiceList(
              key: ValueKey(title),
              title: title,
              searchable: false,
              choices: [for (final t in shown) Choice(t.label, () => widget.onChosen(t), help: t.help, icon: t.icon)],
            ),
          ],
        const SizedBox(height: Gap.m),
        Text(
          "Coolify's API can't create an application from a GitLab App. Use a deploy key here, or the website.",
          style: context.t.caption,
        ),
      ],
    );
  }
}

class PlaceStep extends StatelessWidget {
  const PlaceStep({super.key, required this.places, required this.onChosen});
  final List<Place> places;
  final ValueChanged<Place> onChosen;

  @override
  Widget build(BuildContext context) => ChoiceList(
    title: 'Choose a server',
    subtitle: 'Each row is a server and one of its networks.',
    hint: 'Search servers',
    choices: [
      for (final p in places)
        Choice(
          p.server,
          p.usable ? () => onChosen(p) : null,
          help: p.usable ? p.destination : '${p.destination}. Coolify cannot reach this server.',
          icon: LucideIcons.server,
        ),
    ],
  );
}

class SourceStep extends ConsumerWidget {
  const SourceStep({super.key, required this.provider, required this.onChosen});
  final GitProvider provider;
  final ValueChanged<GitSource> onChosen;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncView(
    value: ref.watch(gitSourcesProvider).whenData((all) => [...all.where((s) => s.provider == provider)]),
    onRetry: () => ref.invalidate(gitSourcesProvider),
    isEmpty: (list) => list.isEmpty,
    empty: EmptyState(
      icon: provider.icon,
      title: 'No ${provider.label} app yet',
      text: 'Connect one first.',
      action: AppButton('Open git sources', onPressed: () => context.push(Routes.settings('sources'))),
    ),
    data: (list) => ChoiceList(
      title: 'Choose a ${provider.label} app',
      choices: [
        for (final s in list)
          Choice(
            s.name,
            s.connected == false ? null : () => onChosen(s),
            help: s.connected == false ? '${s.host}. Not connected yet.' : s.host,
            icon: provider.icon,
          ),
      ],
    ),
  );
}

class RepositoryStep extends ConsumerWidget {
  const RepositoryStep({super.key, required this.source, required this.onChosen});
  final GitSource source;
  final ValueChanged<GitRepository> onChosen;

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
      title: 'Choose a repository',
      hint: 'Search repositories',
      choices: [
        for (final r in list)
          Choice(r.fullName, () => onChosen(r), help: r.description, tag: r.private ? 'Private' : null),
      ],
    ),
  );
}

class BranchStep extends ConsumerWidget {
  const BranchStep({super.key, required this.source, required this.repository, required this.onChosen});
  final GitSource source;
  final GitRepository repository;

  /// Gets an empty text when the branch will be typed.
  final ValueChanged<String> onChosen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (githubApp: source.id, owner: repository.owner, repository: repository.name);
    return AsyncView(
      value: ref.watch(branchesProvider(key)),
      onRetry: () => ref.invalidate(branchesProvider(key)),
      data: (branches) => ChoiceList(
        title: 'Choose a branch',
        hint: 'Search branches',
        choices: [
          for (final b in branches)
            Choice(
              b,
              () => onChosen(b),
              icon: LucideIcons.gitBranch,
              tag: b == repository.defaultBranch ? 'Default' : null,
            ),
          // GitHub sends only the first branches of a large repository.
          Choice('Another branch', () => onChosen(''), help: 'Type its name.', icon: LucideIcons.pencil),
        ],
      ),
    );
  }
}

class ServiceStep extends ConsumerWidget {
  const ServiceStep({super.key, required this.target, required this.onChosen});
  final Target target;
  final ValueChanged<String> onChosen;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncView(
    value: ref.watch(serviceTypesProvider(target)),
    onRetry: () => ref.invalidate(serviceTypesProvider(target)),
    data: (types) => ChoiceList(
      title: 'Choose a service',
      subtitle: '${types.length} available',
      hint: 'Search services',
      choices: [for (final t in types) Choice(serviceName(t), () => onChosen(t))],
    ),
  );
}
