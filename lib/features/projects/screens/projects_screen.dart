import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/projects.dart';
import '../data/projects_repository.dart';
import '../widgets/apps_or_projects.dart';
import '../widgets/details_sections.dart';
import '../widgets/pick_button.dart';

enum _Sort {
  nameUp('Name A–Z'),
  nameDown('Name Z–A'),
  resources('Most resources'),
  environments('Most environments');

  const _Sort(this.label);
  final String label;
}

/// A project with what is known about its contents. Null means not loaded.
typedef _Entry = ({Project project, int? environments, List<ResourceItem>? resources});

class ProjectsScreen extends ConsumerStatefulWidget {
  const ProjectsScreen({super.key});

  @override
  ConsumerState<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends ConsumerState<ProjectsScreen> {
  String _query = '';
  _Sort _sort = _Sort.nameUp;

  Future<void> _create() async {
    String? uuid;
    final ok = await showFormSheet(
      context,
      title: 'New project',
      subtitle: 'A production environment is created with it.',
      fields: const [nameField, descriptionField],
      saveLabel: 'Create project',
      changesOnly: false,
      onSave: (v) async => uuid = await ref.read(projectsRepositoryProvider).create(v),
    );
    if (!ok || !mounted) return;
    ref.invalidate(projectsProvider);
    context.push(Routes.project(uuid!));
  }

  Future<void> _refresh() {
    ref.invalidate(projectEnvironmentsProvider);
    ref.invalidate(resourcesJsonProvider);
    return ref.refresh(projectsProvider.future);
  }

  List<_Entry> _entries(List<Project> projects) {
    final environments = ref.watch(projectEnvironmentsProvider).value;
    final resources = ref.watch(resourceItemsProvider).value;
    final byEnvironment = <int?, List<ResourceItem>>{};
    for (final r in resources ?? const <ResourceItem>[]) {
      (byEnvironment[r.environmentId] ??= []).add(r);
    }
    final q = _query.trim().toLowerCase();
    final list = <_Entry>[
      for (final p in projects)
        if (q.isEmpty || '${p.name} ${p.description ?? ''}'.toLowerCase().contains(q))
          (
            project: p,
            environments: environments?[p.uuid]?.length,
            resources: resources == null || environments?[p.uuid] == null
                ? null
                : [for (final e in environments![p.uuid]!) ...?byEnvironment[e.id]],
          ),
    ];
    int byName(_Entry a, _Entry b) => a.project.name.toLowerCase().compareTo(b.project.name.toLowerCase());
    int most(int? a, int? b) => (b ?? 0).compareTo(a ?? 0);
    return list..sort((a, b) {
      final order = switch (_sort) {
        _Sort.nameUp => 0,
        _Sort.nameDown => byName(b, a),
        _Sort.resources => most(a.resources?.length, b.resources?.length),
        _Sort.environments => most(a.environments, b.environments),
      };
      return order != 0 ? order : byName(a, b);
    });
  }

  @override
  Widget build(BuildContext context) => AppPage(
    title: 'Projects',
    actions: [AppIconButton(LucideIcons.plus, label: 'New project', onPressed: _create)],
    onRefresh: _refresh,
    children: [
      const AppsOrProjects(apps: false),
      AsyncView(
        value: ref.watch(projectsProvider),
        onRetry: () => ref.invalidate(projectsProvider),
        isEmpty: (list) => list.isEmpty,
        empty: EmptyState(
          icon: LucideIcons.layers,
          title: 'No projects yet',
          text: 'Create a project to organize your environments and resources.',
          action: Wrap(
            spacing: Gap.s,
            runSpacing: Gap.s,
            alignment: WrapAlignment.center,
            children: [
              AppButton(
                'Deploy from GitHub',
                icon: LucideIcons.folderGit2,
                kind: ButtonKind.primary,
                onPressed: () {
                  context.push(Routes.import);
                  return null;
                },
              ),
              AppButton('New project', icon: LucideIcons.plus, onPressed: _create),
            ],
          ),
        ),
        data: (projects) {
          final shown = _entries(projects);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SearchField(hint: 'Search projects', onChanged: (v) => setState(() => _query = v)),
              const SizedBox(height: Gap.xs),
              Wrap(
                spacing: Gap.s,
                runSpacing: Gap.s,
                children: [
                  AppButton(
                    'Deploy from GitHub',
                    icon: LucideIcons.folderGit2,
                    kind: ButtonKind.primary,
                    onPressed: () {
                      context.push(Routes.import);
                      return null;
                    },
                  ),
                  PickButton<_Sort>(
                    title: 'Sort',
                    icon: LucideIcons.arrowUpDown,
                    options: [for (final s in _Sort.values) Option(s, s.label)],
                    value: _sort,
                    onChanged: (v) => setState(() => _sort = v),
                  ),
                ],
              ),
              const SizedBox(height: Gap.s),
              if (shown.isEmpty)
                const EmptyState(
                  icon: LucideIcons.searchX,
                  title: 'No matching projects',
                  text: 'Try a different search.',
                )
              else
                AppGrid(children: [for (final e in shown) _ProjectCard(e)]),
            ],
          );
        },
      ),
    ],
  );
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard(this.entry);
  final _Entry entry;

  @override
  Widget build(BuildContext context) {
    final (:project, :environments, :resources) = entry;
    final summary = resources == null ? null : runningSummary(resources);
    final counts = [
      if (environments != null) count(environments, 'environment'),
      if (resources != null) count(resources.length, 'resource'),
    ];
    return AppCard(
      onTap: () => context.push(Routes.project(project.uuid)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppLogo(project.name, sites: [for (final r in resources ?? const <ResourceItem>[]) r.domain]),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(project.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.t.title),
                if (project.description != null)
                  Text(project.description!, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.t.caption),
                const SizedBox(height: Gap.s),
                Wrap(
                  spacing: 12,
                  runSpacing: 2,
                  children: [
                    if (counts.isNotEmpty) Text(counts.join(' · '), style: context.t.caption),
                    if (summary != null) StatusBadge(summary, small: true),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
