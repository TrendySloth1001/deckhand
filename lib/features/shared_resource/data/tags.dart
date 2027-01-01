import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../resource_ref.dart';

class Tag {
  Tag(Json j) : uuid = j.str('uuid') ?? '', name = j.str('name') ?? '';
  final String uuid, name;
}

final tagsProvider = FutureProvider.autoDispose<List<Tag>>(
  (ref) async => [for (final j in await ref.watch(apiProvider).getList('/tags')) Tag(j)],
);

final resourceTagsProvider = FutureProvider.autoDispose.family<List<Tag>, ResourceRef>(
  (ref, r) async => [for (final j in await ref.watch(apiProvider).getList('${r.api}/tags')) Tag(j)],
);

final tagRepositoryProvider = Provider<TagRepository>((ref) => TagRepository(ref.watch(apiProvider)));

/// What a deployment by tag started. Services start without a deployment of their own.
typedef TagDeploy = ({int deployments, List<String> messages});

class TagRepository {
  const TagRepository(this._api);
  final ApiClient _api;

  Future<void> create(String name) => _api.post('/tags', body: {'name': name});
  Future<void> rename(String uuid, String name) => _api.patch('/tags/$uuid', body: {'name': name});
  Future<void> delete(String uuid) => _api.delete('/tags/$uuid');

  Future<void> attach(ResourceRef r, List<String> names) => _api.post('${r.api}/tags', body: {'tag_names': names});
  Future<void> detach(ResourceRef r, String uuid) => _api.delete('${r.api}/tags/$uuid');

  Future<TagDeploy> deploy(String name, {bool force = false}) async {
    final j = await _api.post('/deploy', body: {'tag': name, 'force': force});
    final json = j is Map ? Map<String, dynamic>.from(j) : <String, dynamic>{};
    final said = json['message'];
    return (
      deployments: json.objects('details').length,
      messages: [
        for (final m in said is List ? said : [?said]) '$m',
      ],
    );
  }
}
