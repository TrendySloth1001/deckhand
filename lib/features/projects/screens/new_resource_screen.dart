import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router.dart';
import '../../../ui/ui.dart';
import '../../shared_resource/shared_resource.dart';
import '../data/git_sources.dart';
import '../data/new_resource.dart';
import '../data/projects_repository.dart';
import '../widgets/new_resource_fields.dart';
import '../widgets/new_resource_steps.dart';

/// Creates a resource step by step: what, where, from which source, and then a short form.
class NewResourceScreen extends ConsumerStatefulWidget {
  const NewResourceScreen({super.key, required this.project, required this.environment});
  final String project;

  /// A name or a uuid.
  final String environment;

  @override
  ConsumerState<NewResourceScreen> createState() => _NewResourceScreenState();
}

enum _Step { type, place, source, repository, branch, service, details }

class _NewResourceScreenState extends ConsumerState<NewResourceScreen> {
  NewType? _type;
  Place? _place;
  GitSource? _source;
  GitRepository? _repository;
  String? _branch, _service;

  EnvironmentKey get _key => (project: widget.project, environment: widget.environment);

  _Step get _step {
    final type = _type;
    if (type == null) return _Step.type;
    if (_place == null) return _Step.place;
    return switch (type) {
      NewType.githubApp when _source == null => _Step.source,
      NewType.githubApp when _repository == null => _Step.repository,
      NewType.githubApp when _branch == null => _Step.branch,
      NewType.giteaApp when _source == null => _Step.source,
      NewType.oneClick when _service == null => _Step.service,
      _ => _Step.details,
    };
  }

  /// Takes a choice, and opens the form when nothing else has to be chosen.
  void _choose(VoidCallback change, String environment) {
    setState(change);
    if (_step == _Step.details) _openForm(environment);
  }

  /// Forgets the choice made at [step] and everything after it.
  void _backTo(_Step step) => setState(() {
    if (step.index <= _Step.type.index) _type = null;
    if (step.index <= _Step.place.index) _place = null;
    if (step.index <= _Step.source.index) _source = null;
    if (step.index <= _Step.repository.index) _repository = null;
    _branch = null;
    _service = null;
  });

  Future<void> _openForm(String environment) async {
    final type = _type!;
    var keys = const <PrivateKeyItem>[];
    if (type == NewType.deployKey) {
      final ok = await runAction(
        context,
        () async => keys = await ref.read(gitSourcesRepositoryProvider).privateKeys(),
      );
      if (!ok || !mounted) return;
      if (keys.isEmpty) {
        toast(context, 'Add a private key first, under More.', tone: Tone.warning);
        return;
      }
    }
    final form = NewResourceForm.of(
      type,
      source: _source,
      repository: _repository,
      branch: _branch,
      service: _service,
      keys: keys,
    );
    final target = Target(project: widget.project, environment: environment, place: _place!);
    final repository = ref.read(newResourceRepositoryProvider);
    String? uuid;
    final ok = await showFormSheet(
      context,
      title: type == NewType.oneClick ? 'New ${serviceName(_service!)}' : 'New ${_shortName(type)}',
      subtitle: 'On ${_place!.server}',
      fields: form.fields,
      initial: form.initial,
      saveLabel: 'Create',
      changesOnly: false,
      onSave: (v) async => uuid = await repository.create(type, target, form.body(v)),
    );
    if (!ok || !mounted) return;
    ref.invalidate(environmentProvider(_key));
    ref.invalidate(resourcesJsonProvider);
    context.pushReplacement(type.kind.route(uuid!));
  }

  @override
  Widget build(BuildContext context) {
    final environment = ref.watch(environmentProvider(_key));
    final places = ref.watch(placesProvider);
    void retry() {
      ref.invalidate(environmentProvider(_key));
      ref.invalidate(placesProvider);
    }

    return PopScope(
      canPop: _type == null,
      onPopInvokedWithResult: (did, _) {
        if (!did) _previous(places.value ?? const []);
      },
      child: AppPage(
        title: 'New resource',
        subtitle: environment.hasValue ? Text('In ${environment.requireValue.environment.name}') : null,
        narrow: true,
        children: [
          AsyncView(
            value: environment,
            onRetry: retry,
            data: (e) => AsyncView(
              value: places,
              onRetry: retry,
              isEmpty: (list) => list.isEmpty,
              empty: EmptyState(
                icon: LucideIcons.server,
                title: 'No server to use',
                text: 'Add a server with a destination first.',
                action: AppButton('Open servers', onPressed: () => context.go(Routes.servers)),
              ),
              data: (list) => _body(list, e.environment.uuid),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(List<Place> places, String environment) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_type != null) ...[_choices(places), const SizedBox(height: Gap.m)],
      switch (_step) {
        _Step.type => TypeStep(
          onChosen: (t) => _choose(() {
            _type = t;
            _place = _onlyPlace(places);
          }, environment),
        ),
        _Step.place => PlaceStep(places: places, onChosen: (p) => _choose(() => _place = p, environment)),
        _Step.source => SourceStep(
          provider: _type == NewType.githubApp ? GitProvider.github : GitProvider.gitea,
          onChosen: (s) => _choose(() => _source = s, environment),
        ),
        _Step.repository => RepositoryStep(
          source: _source!,
          onChosen: (r) => _choose(() => _repository = r, environment),
        ),
        _Step.branch => BranchStep(
          source: _source!,
          repository: _repository!,
          onChosen: (b) => _choose(() => _branch = b, environment),
        ),
        _Step.service => ServiceStep(
          target: Target(project: widget.project, environment: environment, place: _place!),
          onChosen: (s) => _choose(() => _service = s, environment),
        ),
        _Step.details => Align(
          alignment: Alignment.centerLeft,
          child: AppButton(
            'Enter details',
            icon: LucideIcons.pencil,
            kind: ButtonKind.primary,
            onPressed: () => _openForm(environment),
          ),
        ),
      },
    ],
  );

  /// One usable place needs no question.
  Place? _onlyPlace(List<Place> places) {
    final usable = places.where((p) => p.usable).toList();
    return usable.length == 1 ? usable.first : null;
  }

  /// What was chosen so far. Tapping a row goes back to that choice.
  List<(_Step, String, String)> _made(List<Place> places) => [
    if (_type != null) (_Step.type, 'Type', _type!.label),
    if (_place != null && _onlyPlace(places) == null)
      (_Step.place, 'Server', '${_place!.server}, ${_place!.destination}'),
    if (_source != null) (_Step.source, 'Source', _source!.name),
    if (_repository != null) (_Step.repository, 'Repository', _repository!.fullName),
    if (_branch != null) (_Step.branch, 'Branch', _branch!.isEmpty ? 'Another branch' : _branch!),
    if (_service != null) (_Step.service, 'Service', serviceName(_service!)),
  ];

  void _previous(List<Place> places) {
    final made = _made(places);
    if (made.isNotEmpty) _backTo(made.last.$1);
  }

  Widget _choices(List<Place> places) => AppSection(
    title: 'Your choices',
    subtitle: 'Tap one to change it.',
    padded: false,
    child: AppRows(
      children: [
        for (final (step, label, value) in _made(places))
          AppRow(title: value, subtitle: Text(label), onTap: () => _backTo(step)),
      ],
    ),
  );
}

String _shortName(NewType type) => switch (type) {
  _ when type.isGit => 'application',
  NewType.dockerfile || NewType.dockerImage => 'application',
  NewType.dockerCompose => 'service',
  _ => '${type.label} database',
};
