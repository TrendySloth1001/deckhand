import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/projects.dart';
import '../data/projects_repository.dart';
import '../widgets/details_sections.dart';

/// A project: its environments, and its settings on a second tab.
class ProjectScreen extends ConsumerStatefulWidget {
  const ProjectScreen(this.uuid, {super.key});
  final String uuid;

  @override
  ConsumerState<ProjectScreen> createState() => _ProjectScreenState();
}

class _ProjectScreenState extends ConsumerState<ProjectScreen> {
  String _tab = 'environments';

  ProjectsRepository get _repository => ref.read(projectsRepositoryProvider);

  void _changed() {
    ref.invalidate(projectProvider(widget.uuid));
    ref.invalidate(projectsProvider);
  }

  Future<void> _createEnvironment() async {
    String? uuid;
    final ok = await showFormSheet(
      context,
      title: 'New environment',
      fields: const [nameField],
      saveLabel: 'Create environment',
      changesOnly: false,
      onSave: (v) async => uuid = await _repository.createEnvironment(widget.uuid, v['name']! as String),
    );
    if (!ok || !mounted) return;
    _changed();
    context.push(Routes.environment(widget.uuid, uuid!));
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(projectProvider(widget.uuid));
    final resources = ref.watch(resourceItemsProvider).value;
    return AppPage(
      title: value.value?.name ?? 'Project',
      actions: [
        if (value.hasValue) AppIconButton(LucideIcons.plus, label: 'New environment', onPressed: _createEnvironment),
      ],
      tabs: AppTabs(
        tabs: const [AppTab('environments', 'Environments'), AppTab('settings', 'Settings')],
        selected: _tab,
        onSelect: (t) => setState(() => _tab = t),
      ),
      onRefresh: () {
        ref.invalidate(resourcesJsonProvider);
        return ref.refresh(projectProvider(widget.uuid).future);
      },
      children: [
        AsyncView(
          value: value,
          onRetry: () => ref.invalidate(projectProvider(widget.uuid)),
          data: (p) => _tab == 'settings' ? _settings(p, resources) : _environments(p, resources),
        ),
      ],
    );
  }

  Widget _environments(Project project, List<ResourceItem>? resources) => project.environments.isEmpty
      ? EmptyState(
          icon: LucideIcons.layers,
          title: 'No environments yet',
          text: "Add an environment to start organizing this project's resources.",
          action: AppButton(
            'New environment',
            icon: LucideIcons.plus,
            kind: ButtonKind.primary,
            onPressed: _createEnvironment,
          ),
        )
      : AppGrid(
          children: [
            for (final e in project.environments)
              _EnvironmentCard(
                project: project,
                environment: e,
                resources: resources?.where((r) => r.environmentId == e.id).toList(),
              ),
          ],
        );

  Widget _settings(Project project, List<ResourceItem>? resources) {
    final environments = {for (final e in project.environments) e.id};
    final inUse = resources?.any((r) => environments.contains(r.environmentId)) ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NameSection(
          title: 'Project details',
          name: project.name,
          description: project.description,
          onSave: (v) async {
            await _repository.update(project.uuid, v);
            _changed();
          },
        ),
        const SizedBox(height: Gap.m),
        const SharedVariablesLink(),
        const SizedBox(height: Gap.m),
        DeleteZone(
          what: 'project',
          name: project.name,
          text: inUse
              ? 'This project still has resources. Delete or move them first.'
              : 'Deletes the project and its environments. This cannot be undone.',
          warning: 'All environments inside this project are deleted as well.',
          blocked: inUse,
          onDelete: () => _repository.delete(project.uuid),
          onDeleted: () {
            if (!mounted) return;
            ref.invalidate(projectsProvider);
            context.canPop() ? context.pop() : context.go(Routes.projects);
          },
        ),
      ],
    );
  }
}

/// Shared variables have their own page, under More.
class SharedVariablesLink extends StatelessWidget {
  const SharedVariablesLink({super.key});

  @override
  Widget build(BuildContext context) => AppSection(
    padded: false,
    child: AppRows(
      children: [
        AppRow(
          title: 'Shared variables',
          leading: const RowIcon(LucideIcons.variable),
          subtitle: const Text('Values that several resources can use.'),
          onTap: () => context.push(Routes.settings('shared-variables')),
        ),
      ],
    ),
  );
}

class _EnvironmentCard extends StatelessWidget {
  const _EnvironmentCard({required this.project, required this.environment, required this.resources});
  final Project project;
  final ProjectEnvironment environment;
  final List<ResourceItem>? resources;

  @override
  Widget build(BuildContext context) {
    final summary = resources == null ? null : runningSummary(resources!);
    return AppCard(
      padding: EdgeInsets.zero,
      child: AppRow(
        title: environment.name,
        leading: const RowIcon(LucideIcons.layers),
        onTap: () => context.push(Routes.environment(project.uuid, environment.uuid)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (environment.description != null)
              Text(environment.description!, maxLines: 2, overflow: TextOverflow.ellipsis),
            if (resources != null)
              Wrap(
                spacing: 12,
                runSpacing: 2,
                children: [
                  Text(count(resources!.length, 'resource')),
                  if (summary != null) StatusBadge(summary, small: true),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
