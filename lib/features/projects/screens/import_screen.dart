import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/git_sources.dart';
import '../data/new_resource.dart';
import '../data/projects.dart';
import '../data/projects_repository.dart';
import '../widgets/choice_list.dart';
import '../widgets/new_resource_fields.dart';
import '../widgets/new_resource_steps.dart';

/// From a repository on GitHub to a running deployment, without having to make a project first.
class ImportScreen extends ConsumerStatefulWidget {
  const ImportScreen({super.key});

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

enum _Step { source, repository, branch, project, environment, place, details }

class _ImportScreenState extends ConsumerState<ImportScreen> {
  GitSource? _source;
  GitRepository? _repository;

  /// A public repository, by an address typed in the form, instead of a GitHub App.
  bool _public = false;
  String? _branch;
  ({String? uuid, String name})? _project;
  ProjectEnvironment? _environment;
  List<ProjectEnvironment> _environments = const [];
  Place? _place;

  /// Set once the new project exists, so that trying again after an error doesn't make a second one.
  ({String uuid, String environment})? _made;

  GitSource? _only(List<GitSource> sources) => sources.length == 1 ? sources.first : null;
  Place? _onlyPlace(List<Place> places) {
    final usable = places.where((p) => p.usable).toList();
    return usable.length == 1 ? usable.first : null;
  }

  _Step _step(List<GitSource> sources, List<Place> places) {
    if (!_public) {
      if ((_source ?? _only(sources)) == null) return _Step.source;
      if (_repository == null) return _Step.repository;
      if (_branch == null) return _Step.branch;
    }
    if (_project == null) return _Step.project;
    if (_project!.uuid != null && _environment == null) return _Step.environment;
    if ((_place ?? _onlyPlace(places)) == null) return _Step.place;
    return _Step.details;
  }

  void _choose(VoidCallback change, List<GitSource> sources, List<Place> places) {
    setState(change);
    if (_step(sources, places) == _Step.details) _openForm(sources, places);
  }

  void _backTo(_Step step) => setState(() {
    if (step.index <= _Step.source.index) {
      _source = null;
      _public = false;
    }
    if (step.index <= _Step.repository.index) _repository = null;
    if (step.index <= _Step.branch.index) _branch = null;
    if (step.index <= _Step.project.index) _project = null;
    if (step.index <= _Step.environment.index) _environment = null;
    _place = null;
  });

  Future<void> _useProject(Project project, List<GitSource> sources, List<Place> places) async {
    final ok = await runAction(
      context,
      () async => _environments = await ref.read(projectsRepositoryProvider).environments(project.uuid),
    );
    if (!ok || !mounted) return;
    if (_environments.isEmpty) {
      toast(context, 'This project has no environment yet.', tone: Tone.warning);
      return;
    }
    _choose(
      () {
        _project = (uuid: project.uuid, name: project.name);
        _environment = _environments.length == 1 ? _environments.first : null;
      },
      sources,
      places,
    );
  }

  Future<String> _create(Map<String, Object?> body, NewType type, Place place) async {
    final projects = ref.read(projectsRepositoryProvider);
    var project = _project!.uuid, environment = _environment?.uuid;
    if (project == null) {
      var made = _made;
      if (made == null) {
        final uuid = await projects.create({'name': _project!.name});
        final first = (await projects.environments(uuid)).firstOrNull?.uuid;
        made = (uuid: uuid, environment: first ?? await projects.createEnvironment(uuid, 'production'));
        _made = made;
      }
      (uuid: project, environment: environment) = made;
    }
    return ref
        .read(newResourceRepositoryProvider)
        .create(type, Target(project: project, environment: environment!, place: place), body);
  }

  Future<void> _openForm(List<GitSource> sources, List<Place> places) async {
    final type = _public ? NewType.publicGit : NewType.githubApp;
    final place = (_place ?? _onlyPlace(places))!;
    final form = NewResourceForm.of(
      type,
      source: _source ?? _only(sources),
      repository: _repository,
      branch: _branch,
      withDomain: true,
    );
    String? uuid;
    var deploys = false;
    final ok = await showFormSheet(
      context,
      title: _repository?.name ?? 'Public repository',
      subtitle: 'In ${_project!.name}, on ${place.server}',
      fields: form.fields,
      initial: {...form.initial, 'name': _repository?.name, 'instant_deploy': true},
      saveLabel: 'Create',
      changesOnly: false,
      onSave: (v) async {
        deploys = v['instant_deploy'] == true;
        uuid = await _create(form.body(v), type, place);
      },
    );
    if (!mounted) return;
    ref
      ..invalidate(projectsProvider)
      ..invalidate(projectEnvironmentsProvider)
      ..invalidate(resourcesJsonProvider);
    if (!ok) return;
    // Back from the deployments leads to the app itself.
    final router = GoRouter.of(context)..pushReplacement(Routes.application(uuid!));
    if (deploys) router.push(Routes.application(uuid!, tab: 'deployments'));
  }

  @override
  Widget build(BuildContext context) {
    final github = ref
        .watch(gitSourcesProvider)
        .whenData((all) => [...all.where((s) => s.provider == GitProvider.github && s.connected != false)]);
    final places = ref.watch(placesProvider);
    void retry() {
      ref.invalidate(gitSourcesProvider);
      ref.invalidate(placesProvider);
    }

    final sources = github.value ?? const <GitSource>[];
    final made = _madeChoices(sources, places.value ?? const []);
    return PopScope(
      canPop: made.isEmpty,
      onPopInvokedWithResult: (did, _) {
        if (!did) _backTo(made.last.$1);
      },
      child: AppPage(
        title: 'Deploy from GitHub',
        narrow: true,
        children: [
          AsyncView(
            value: github,
            onRetry: retry,
            data: (sources) => AsyncView(
              value: places,
              onRetry: retry,
              isEmpty: (list) => list.isEmpty,
              empty: EmptyState(
                icon: LucideIcons.server,
                title: 'No server to use',
                text: 'Add a server with a destination first.',
                action: AppButton('Open servers', onPressed: () => context.go(Routes.servers)),
              ),
              data: (places) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (made.isNotEmpty) ...[
                    AppSection(
                      title: 'Your choices',
                      subtitle: 'Tap one to change it.',
                      padded: false,
                      child: AppRows(
                        children: [
                          for (final (step, label, value) in made)
                            AppRow(title: value, subtitle: Text(label), onTap: () => _backTo(step)),
                        ],
                      ),
                    ),
                    const SizedBox(height: Gap.m),
                  ],
                  _body(sources, places),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(List<GitSource> sources, List<Place> places) {
    void choose(VoidCallback change) => _choose(change, sources, places);
    return switch (_step(sources, places)) {
      _Step.source =>
        sources.isEmpty
            ? _notConnected()
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ChoiceList(
                    title: 'Choose a GitHub app',
                    choices: [
                      for (final s in sources)
                        Choice(s.name, () => choose(() => _source = s), help: s.host, icon: GitProvider.github.icon),
                    ],
                  ),
                  _publicButton(),
                ],
              ),
      _Step.repository => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RepositoryStep(
            source: (_source ?? _only(sources))!,
            onChosen: (r) => choose(() {
              _repository = r;
              _made = null;
            }),
          ),
          _publicButton(),
        ],
      ),
      _Step.branch => BranchStep(
        source: (_source ?? _only(sources))!,
        repository: _repository!,
        onChosen: (b) => choose(() => _branch = b),
      ),
      _Step.project => AsyncView(
        value: ref.watch(projectsProvider),
        onRetry: () => ref.invalidate(projectsProvider),
        data: (projects) => ChoiceList(
          title: 'Choose a project',
          hint: 'Search projects',
          choices: [
            Choice(
              'New project',
              () => choose(() => _project = (uuid: null, name: _repository?.name ?? 'From GitHub')),
              help: 'Named ${_repository?.name ?? 'From GitHub'}',
              icon: LucideIcons.plus,
            ),
            for (final p in projects)
              Choice(p.name, () => _useProject(p, sources, places), help: p.description, icon: LucideIcons.layers),
          ],
        ),
      ),
      _Step.environment => ChoiceList(
        title: 'Choose an environment',
        choices: [for (final e in _environments) Choice(e.name, () => choose(() => _environment = e))],
      ),
      _Step.place => PlaceStep(places: places, onChosen: (p) => choose(() => _place = p)),
      _Step.details => Align(
        alignment: Alignment.centerLeft,
        child: AppButton(
          'Enter details',
          icon: LucideIcons.pencil,
          kind: ButtonKind.primary,
          onPressed: () => _openForm(sources, places),
        ),
      ),
    };
  }

  Widget _notConnected() => EmptyState(
    icon: GitProvider.github.icon,
    title: 'GitHub is not connected yet',
    text:
        "Connect a GitHub App on Coolify's website, under Sources. Private repositories and automatic "
        'deployments need it. Public repositories work without it.',
    action: Wrap(
      spacing: Gap.s,
      runSpacing: Gap.s,
      alignment: WrapAlignment.center,
      children: [
        AppButton('Open git sources', onPressed: () => context.push(Routes.settings('sources'))),
        AppButton('Use a public address', onPressed: () => setState(() => _public = true)),
      ],
    ),
  );

  Widget _publicButton() => Padding(
    padding: const EdgeInsets.only(top: Gap.m),
    child: Align(
      alignment: Alignment.centerLeft,
      child: AppButton(
        'Use a public address instead',
        icon: LucideIcons.globe,
        onPressed: () => setState(() => _public = true),
      ),
    ),
  );

  /// What was chosen so far, without what needed no question.
  List<(_Step, String, String)> _madeChoices(List<GitSource> sources, List<Place> places) => [
    if (_public) (_Step.source, 'Source', 'Public repository'),
    if (_source != null && _only(sources) == null) (_Step.source, 'GitHub app', _source!.name),
    if (_repository != null) (_Step.repository, 'Repository', _repository!.fullName),
    if (_branch != null) (_Step.branch, 'Branch', _branch!.isEmpty ? 'Another branch' : _branch!),
    if (_project != null)
      (_Step.project, 'Project', _project!.uuid == null ? 'New: ${_project!.name}' : _project!.name),
    if (_environment != null && _environments.length > 1) (_Step.environment, 'Environment', _environment!.name),
    if (_place != null && _onlyPlace(places) == null)
      (_Step.place, 'Server', '${_place!.server}, ${_place!.destination}'),
  ];
}
