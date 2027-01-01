import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../../ui/ui.dart';
import '../data/envs.dart';
import '../data/operations.dart';
import '../widgets/common.dart';
import '../widgets/env_form.dart';
import '../widgets/env_row.dart';

/// A scope to choose, and how a variable refers to it.
typedef _Place = ({EnvScope scope, String label});

final _serverPlacesProvider = FutureProvider.autoDispose<List<_Place>>(
  (ref) async => [
    for (final s in await ref.watch(apiProvider).getList('/servers'))
      (scope: EnvScope.server(s.str('uuid') ?? ''), label: s.str('name') ?? 'Server'),
  ],
);

final _projectPlacesProvider = FutureProvider.autoDispose<List<_Place>>(
  (ref) async => [
    for (final p in await ref.watch(apiProvider).getList('/projects'))
      (scope: EnvScope.project(p.str('uuid') ?? ''), label: p.str('name') ?? 'Project'),
  ],
);

final _environmentPlacesProvider = FutureProvider.autoDispose<List<_Place>>(
  (ref) async => [
    for (final e in await ref.watch(environmentsProvider.future))
      (scope: EnvScope.environment(e.projectUuid, e.uuid), label: '${e.project} / ${e.name}'),
  ],
);

/// Variables that many resources can use.
class SharedVariablesScreen extends ConsumerStatefulWidget {
  const SharedVariablesScreen({super.key, this.tab});
  final String? tab;
  @override
  ConsumerState<SharedVariablesScreen> createState() => _SharedVariablesScreenState();
}

class _SharedVariablesScreenState extends ConsumerState<SharedVariablesScreen> {
  static const _tabs = [
    AppTab('team', 'Team'),
    AppTab('project', 'Project'),
    AppTab('environment', 'Environment'),
    AppTab('server', 'Server'),
  ];
  late String _tab = _tabs.any((t) => t.id == widget.tab) ? widget.tab! : 'team';
  final _chosen = <String, EnvScope>{};

  FutureProvider<List<_Place>>? get _places => switch (_tab) {
    'project' => _projectPlacesProvider,
    'environment' => _environmentPlacesProvider,
    'server' => _serverPlacesProvider,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final places = _places;
    return AppPage(
      title: 'Shared variables',
      narrow: true,
      tabs: AppTabs(tabs: _tabs, selected: _tab, onSelect: (t) => setState(() => _tab = t)),
      onRefresh: () async {
        ref.invalidate(envsProvider);
        ref.invalidate(environmentsProvider);
        if (places != null) ref.invalidate(places);
      },
      children: [
        if (places == null)
          _list(const EnvScope.team())
        else
          AsyncView(
            key: ValueKey(_tab),
            value: ref.watch(places),
            onRetry: () => ref.invalidate(places),
            isEmpty: (p) => p.isEmpty,
            empty: EmptyState(icon: LucideIcons.variable, title: 'There is no $_tab yet'),
            data: (all) {
              final now = all.any((p) => p.scope == _chosen[_tab]) ? _chosen[_tab]! : all.first.scope;
              return SectionColumn([
                AppSelect<EnvScope>(
                  label: _tabs.firstWhere((t) => t.id == _tab).label,
                  value: now,
                  options: [for (final p in all) Option(p.scope, p.label)],
                  onChanged: (s) => setState(() => _chosen[_tab] = s),
                ),
                _list(now),
              ]);
            },
          ),
      ],
    );
  }

  Widget _list(EnvScope scope) {
    final value = ref.watch(envsProvider(scope));
    return AppSection(
      title: 'Variables',
      subtitle: 'Use one in a resource as {{$_tab.NAME}}',
      padded: false,
      actions: [
        if (value.hasValue) AppButton('Add', icon: LucideIcons.plus, onPressed: () => addEnv(context, ref, scope)),
      ],
      child: AsyncView(
        value: value,
        onRetry: () => ref.invalidate(envsProvider(scope)),
        data: (envs) => EnvList(
          key: ValueKey(scope),
          scope: scope,
          envs: envs,
          empty: const EmptyState(
            icon: LucideIcons.variable,
            title: 'No shared variables',
            text: 'Add one to use the same value in many resources.',
          ),
        ),
      ),
    );
  }
}
