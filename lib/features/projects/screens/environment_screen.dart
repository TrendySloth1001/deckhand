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
import '../widgets/pick_button.dart';
import '../widgets/resource_tile.dart';
import 'project_screen.dart';

/// An environment: its resources by kind, and its settings on a second tab.
class EnvironmentScreen extends ConsumerStatefulWidget {
  const EnvironmentScreen({super.key, required this.project, required this.environment});
  final String project;

  /// A name or a uuid.
  final String environment;

  @override
  ConsumerState<EnvironmentScreen> createState() => _EnvironmentScreenState();
}

class _EnvironmentScreenState extends ConsumerState<EnvironmentScreen> {
  String _tab = 'resources', _query = '', _type = '', _status = '', _server = '';

  EnvironmentKey get _key => (project: widget.project, environment: widget.environment);
  ProjectsRepository get _repository => ref.read(projectsRepositoryProvider);

  void _new() => context.push(Routes.newResource(widget.project, widget.environment));

  void _reload() {
    ref.invalidate(environmentProvider(_key));
    ref.invalidate(allResourcesProvider);
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(environmentProvider(_key));
    final project = ref.watch(projectProvider(widget.project)).value;
    return AppPage(
      title: value.value?.environment.name ?? 'Environment',
      subtitle: project == null ? null : Text(project.name),
      actions: [if (value.hasValue) AppIconButton(LucideIcons.plus, label: 'New resource', onPressed: _new)],
      tabs: AppTabs(
        tabs: const [AppTab('resources', 'Resources'), AppTab('settings', 'Settings')],
        selected: _tab,
        onSelect: (t) => setState(() => _tab = t),
      ),
      onRefresh: () => ref.refresh(environmentProvider(_key).future),
      children: [
        AsyncView(
          value: value,
          onRetry: () => ref.invalidate(environmentProvider(_key)),
          data: (d) => _tab == 'settings' ? _settings(d) : _resources(d.resources),
        ),
      ],
    );
  }

  Widget _resources(List<ResourceItem> all) {
    if (all.isEmpty) {
      return EmptyState(
        icon: LucideIcons.layers,
        title: 'No resources yet',
        text: 'Add an application, database or service to this environment.',
        action: AppButton('New resource', icon: LucideIcons.plus, kind: ButtonKind.primary, onPressed: _new),
      );
    }
    final shown = [
      for (final r in all)
        if (r.matches(_query) &&
            (_type.isEmpty || r.type == _type) &&
            (_status.isEmpty || r.status.label == _status) &&
            (_server.isEmpty || r.server == _server))
          r,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final servers = {for (final r in all) ?r.server};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SearchField(hint: 'Search resources', onChanged: (v) => setState(() => _query = v)),
        const SizedBox(height: Gap.xs),
        Wrap(
          spacing: Gap.s,
          children: [
            _filter('Type', 'All types', _type, all.map((r) => r.type), (v) => _type = v),
            _filter('Status', 'Any status', _status, all.map((r) => r.status.label), (v) => _status = v),
            if (servers.length > 1) _filter('Server', 'All servers', _server, servers, (v) => _server = v),
          ],
        ),
        const SizedBox(height: Gap.s),
        if (shown.isEmpty)
          const EmptyState(
            icon: LucideIcons.searchX,
            title: 'No matching resources',
            text: 'Try a different search or filter.',
          )
        else
          AppGrid(
            minWidth: 420,
            children: [
              for (final (kind, title) in const [
                (ResourceKind.application, 'Applications'),
                (ResourceKind.database, 'Databases'),
                (ResourceKind.service, 'Services'),
              ])
                if (shown.any((r) => r.kind == kind)) _group(title, [...shown.where((r) => r.kind == kind)]),
            ],
          ),
      ],
    );
  }

  Widget _filter(String title, String any, String value, Iterable<String> found, void Function(String) set) =>
      PickButton<String>(
        title: title,
        icon: LucideIcons.listFilter,
        options: [
          Option('', any),
          // The chosen one stays, even when nothing has it any more.
          for (final v in {...found, if (value.isNotEmpty) value}.toList()..sort()) Option(v, v),
        ],
        value: value,
        onChanged: (v) => setState(() => set(v)),
      );

  Widget _group(String title, List<ResourceItem> items) => AppSection(
    title: title,
    subtitle: count(items.length, 'resource'),
    padded: false,
    child: AppRows(
      children: [for (final r in items) ResourceTile(r, key: ValueKey(r.uuid), onChanged: _reload)],
    ),
  );

  Widget _settings(EnvironmentDetails details) {
    final environment = details.environment;
    final inUse = details.resources.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NameSection(
          title: 'Environment details',
          name: environment.name,
          description: environment.description,
          onSave: (v) async {
            await _repository.updateEnvironment(widget.project, environment.uuid, v);
            ref.invalidate(projectProvider(widget.project));
            if (!mounted) return;
            if (widget.environment == environment.uuid) {
              ref.invalidate(environmentProvider(_key));
            } else {
              // Opened by its name, which may have changed just now.
              context.replace(Routes.environment(widget.project, environment.uuid));
            }
          },
        ),
        const SizedBox(height: Gap.m),
        const SharedVariablesLink(),
        const SizedBox(height: Gap.m),
        DeleteZone(
          what: 'environment',
          name: environment.name,
          text: inUse
              ? 'This environment still has resources. Delete or move them first.'
              : 'Deletes this environment. This cannot be undone.',
          warning: 'This environment is deleted for good.',
          blocked: inUse,
          onDelete: () => _repository.deleteEnvironment(widget.project, environment.uuid),
          onDeleted: () {
            if (!mounted) return;
            ref.invalidate(projectProvider(widget.project));
            context.canPop() ? context.pop() : context.go(Routes.project(widget.project));
          },
        ),
      ],
    );
  }
}
