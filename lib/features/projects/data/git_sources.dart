import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../../../ui/ui.dart';
import 'projects_repository.dart';

enum GitProvider {
  github('GitHub', 'github-apps', LucideIcons.folderGit2),
  gitlab('GitLab', 'gitlab-apps', LucideIcons.gitMerge),
  gitea('Gitea / Forgejo', 'gitea-apps', LucideIcons.gitBranch);

  const GitProvider(this.label, this.path, this.icon);
  final String label;
  final String path;
  final IconData icon;

  /// Coolify's API can only list Gitea apps.
  bool get editable => this != gitea;
}

@immutable
class GitSource {
  const GitSource({
    required this.provider,
    required this.id,
    required this.uuid,
    required this.name,
    required this.values,
  });

  factory GitSource.fromJson(GitProvider provider, Json j) => GitSource(
    provider: provider,
    id: j.integer('id') ?? 0,
    uuid: j.str('uuid') ?? '',
    name: j.str('name') ?? provider.label,
    values: j,
  );

  final GitProvider provider;

  /// These routes take the number, not the uuid.
  final int id;
  final String uuid;
  final String name;

  /// Every field as the API sent it. Holds secrets when the token may read them, so it is never printed.
  final Json values;

  String get host => Uri.tryParse(values.str('html_url') ?? '')?.host ?? '';

  /// The built-in source for public repositories, which has nothing to set up.
  bool get isPublic => values.boolean('is_public') ?? false;

  /// Null when Coolify doesn't say.
  bool? get connected => switch (provider) {
    GitProvider.github => values.integer('installation_id') != null,
    GitProvider.gitea => values.boolean('is_connected'),
    GitProvider.gitlab => values.containsKey('access_token') ? values.str('access_token') != null : null,
  };
}

@immutable
class GitRepository {
  const GitRepository({
    required this.owner,
    required this.name,
    this.defaultBranch,
    this.private = false,
    this.description,
  });

  factory GitRepository.fromJson(Json j) => GitRepository(
    owner: j.object('owner')?.str('login') ?? (j.str('full_name') ?? '').split('/').first,
    name: j.str('name') ?? '',
    defaultBranch: j.str('default_branch'),
    private: j.boolean('private') ?? false,
    description: j.str('description'),
  );

  final String owner;
  final String name;
  final String? defaultBranch;
  final bool private;
  final String? description;
  String get fullName => '$owner/$name';
}

@immutable
class PrivateKeyItem {
  const PrivateKeyItem({required this.id, required this.uuid, required this.name});
  final int? id;
  final String uuid;
  final String name;
}

class GitSourcesRepository {
  const GitSourcesRepository(this._api);
  final ApiClient _api;

  Future<List<GitSource>> list() async {
    final lists = await Future.wait([for (final p in GitProvider.values) _api.getList('/${p.path}')]);
    return [
      for (final p in GitProvider.values)
        for (final j in lists[p.index]) GitSource.fromJson(p, j),
    ].where((s) => !s.isPublic).toList();
  }

  Future<void> create(GitProvider provider, Map<String, Object?> values) =>
      _api.post('/${provider.path}', body: withoutNulls(values));

  /// Coolify makes a new API address from a changed web address unless it gets one, so the one that is
  /// shown goes along.
  Future<void> update(GitSource source, Map<String, Object?> values) => _api.patch(
    '/${source.provider.path}/${source.id}',
    body: {if (values.containsKey('html_url')) 'api_url': ?source.values.str('api_url'), ...values},
  );
  Future<void> delete(GitSource source) => _api.delete('/${source.provider.path}/${source.id}');

  Future<List<GitRepository>> repositories(int githubApp) async => [
    for (final j in (await _api.getObject('/github-apps/$githubApp/repositories')).objects('repositories'))
      GitRepository.fromJson(j),
  ];

  Future<List<String>> branches(int githubApp, String owner, String repository) async => [
    for (final j in (await _api.getObject(
      '/github-apps/$githubApp/repositories/$owner/$repository/branches',
    )).objects('branches'))
      ?j.str('name'),
  ];

  Future<List<PrivateKeyItem>> privateKeys() async => [
    for (final j in await _api.getList('/security/keys'))
      PrivateKeyItem(id: j.integer('id'), uuid: j.str('uuid') ?? '', name: j.str('name') ?? 'Key'),
  ];
}

final gitSourcesRepositoryProvider = Provider((ref) => GitSourcesRepository(ref.watch(apiProvider)));

final gitSourcesProvider = FutureProvider.autoDispose((ref) => ref.watch(gitSourcesRepositoryProvider).list());

final repositoriesProvider = FutureProvider.autoDispose.family<List<GitRepository>, int>(
  (ref, githubApp) => ref.watch(gitSourcesRepositoryProvider).repositories(githubApp),
);

typedef BranchesKey = ({int githubApp, String owner, String repository});

final branchesProvider = FutureProvider.autoDispose.family<List<String>, BranchesKey>(
  (ref, k) => ref.watch(gitSourcesRepositoryProvider).branches(k.githubApp, k.owner, k.repository),
);

final privateKeyItemsProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(gitSourcesRepositoryProvider).privateKeys(),
);
