import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/format/format.dart';
import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/projects_repository.dart';
import '../widgets/apps_or_projects.dart';
import '../widgets/pick_button.dart';

enum _Show {
  apps('Apps'),
  databases('Databases'),
  everything('Everything'),
  trouble('Not running');

  const _Show(this.label);
  final String label;

  bool has(ResourceItem r) => switch (this) {
    apps => r.kind != ResourceKind.database,
    databases => r.kind == ResourceKind.database,
    everything => true,
    trouble => !r.healthy,
  };
}

/// Every app of every project on one page, under the names of their projects.
class AppsScreen extends ConsumerStatefulWidget {
  const AppsScreen({super.key, this.show});

  /// The name of a filter to begin with.
  final String? show;

  @override
  ConsumerState<AppsScreen> createState() => _AppsScreenState();
}

class _AppsScreenState extends ConsumerState<AppsScreen> {
  String _query = '';
  late _Show _show = _Show.values.asNameMap()[widget.show] ?? _Show.apps;

  Future<void> _refresh() {
    ref
      ..invalidate(projectsProvider)
      ..invalidate(projectEnvironmentsProvider)
      ..invalidate(resourcesJsonProvider);
    return ref.read(resourceItemsProvider.future);
  }

  /// Name of the project and its resources. Without a name as long as it isn't known.
  List<(String?, List<ResourceItem>)> _groups(List<ResourceItem> all) {
    final projects = ref.watch(projectsProvider).value, environments = ref.watch(projectEnvironmentsProvider).value;
    final projectOf = <int?, String>{
      if (projects != null && environments != null)
        for (final p in projects)
          for (final e in environments[p.uuid] ?? const []) e.id: p.name,
    };
    final q = _query.trim().toLowerCase();
    final groups = <String?, List<ResourceItem>>{};
    for (final r in all) {
      if (!_show.has(r)) continue;
      final project = projectOf[r.environmentId];
      if (r.matches(_query) || (project?.toLowerCase().contains(q) ?? false)) (groups[project] ??= []).add(r);
    }
    return [
      for (final e in groups.entries)
        (e.key, e.value..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()))),
    ]..sort((a, b) => (a.$1 ?? '\uffff').toLowerCase().compareTo((b.$1 ?? '\uffff').toLowerCase()));
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(resourceItemsProvider);
    return AppPage(
      title: 'Apps',
      onRefresh: _refresh,
      actions: [
        AppIconButton(
          LucideIcons.folderGit2,
          label: 'Deploy from GitHub',
          onPressed: () => context.push(Routes.import),
        ),
      ],
      notices: [
        if (value.hasError && value.hasValue)
          Callout('${errorText(value.error!)} Showing what was loaded before.', tone: Tone.warning),
      ],
      children: [
        const AppsOrProjects(apps: true),
        AsyncView(
          value: value,
          onRetry: () => ref.invalidate(resourcesJsonProvider),
          isEmpty: (list) => list.isEmpty,
          empty: EmptyState(
            icon: LucideIcons.layoutGrid,
            title: 'No apps yet',
            text: 'Deploy a repository, and it shows up here.',
            action: AppButton(
              'Deploy from GitHub',
              icon: LucideIcons.folderGit2,
              kind: ButtonKind.primary,
              onPressed: () {
                context.push(Routes.import);
                return null;
              },
            ),
          ),
          data: (all) {
            final groups = _groups(all);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SearchField(hint: 'Search apps and projects', onChanged: (v) => setState(() => _query = v)),
                const SizedBox(height: Gap.xs),
                Align(
                  alignment: Alignment.centerLeft,
                  child: PickButton<_Show>(
                    title: 'Show',
                    icon: LucideIcons.listFilter,
                    options: [for (final s in _Show.values) Option(s, s.label)],
                    value: _show,
                    onChanged: (v) => setState(() => _show = v),
                  ),
                ),
                if (groups.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: Gap.m),
                    child: _show == _Show.trouble && _query.isEmpty
                        ? const EmptyState(icon: LucideIcons.circleCheck, title: 'Everything is running')
                        : const EmptyState(
                            icon: LucideIcons.searchX,
                            title: 'Nothing matches',
                            text: 'Try another search or filter.',
                          ),
                  ),
                for (final (project, list) in groups)
                  Padding(
                    key: ValueKey(project),
                    padding: const EdgeInsets.only(top: Gap.m),
                    child: AppSection(
                      title: project ?? (groups.length == 1 ? _show.label : 'Other'),
                      subtitle: _summary(list),
                      padded: false,
                      child: AppRows(
                        children: [
                          for (final r in list)
                            ResourceTile(
                              r,
                              key: ValueKey(r.uuid),
                              onChanged: () => ref.invalidate(resourcesJsonProvider),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  String _summary(List<ResourceItem> list) {
    final ok = list.where((r) => r.healthy).length;
    return ok == list.length ? '${count(ok, 'resource')}, all running' : '$ok of ${list.length} running';
  }
}
