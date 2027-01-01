import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import 'servers_repository.dart';

/// Things that servers need and that work the same way in the API: a list, one by uuid, create, change and delete.
enum ItemKind {
  key('/security/keys', 'private key'),
  cloudToken('/cloud-tokens', 'cloud token'),
  cloudInit('/cloud-init-scripts', 'cloud-init script'),
  destination('/destinations', 'destination');

  const ItemKind(this.path, this.noun);
  final String path;
  final String noun;
}

typedef ItemKey = (ItemKind kind, String uuid);

final itemsProvider = FutureProvider.autoDispose.family<List<Json>, ItemKind>(
  (ref, kind) => ref.watch(apiProvider).getList(kind.path),
);

final itemProvider = FutureProvider.autoDispose.family<Json, ItemKey>(
  (ref, key) => ref.watch(apiProvider).getObject('${key.$1.path}/${key.$2}'),
);

final serverDestinationsProvider = FutureProvider.autoDispose.family<List<Json>, String>(
  (ref, uuid) => ref.watch(apiProvider).getList('/servers/$uuid/destinations'),
);

extension ItemActions on WidgetRef {
  /// Creates an item and returns its uuid. [path] is for items that are created elsewhere than they are listed.
  Future<String> createItem(ItemKind kind, Json body, {String? path}) async {
    final answer = await read(apiProvider).post(path ?? kind.path, body: body);
    invalidateItems(kind);
    return (answer as Map)['uuid'] as String;
  }

  Future<void> updateItem(ItemKey key, Json changes) async {
    await read(apiProvider).patch('${key.$1.path}/${key.$2}', body: changes);
    invalidate(itemProvider(key));
    invalidateItems(key.$1);
  }

  Future<void> deleteItem(ItemKey key) async {
    await read(apiProvider).delete('${key.$1.path}/${key.$2}');
    invalidateItems(key.$1);
  }

  void invalidateItems(ItemKind kind) {
    invalidate(itemsProvider(kind));
    if (kind == ItemKind.destination) invalidate(serverDestinationsProvider);
  }

  void invalidateServer(String uuid) {
    invalidate(serverProvider(uuid));
    invalidate(serversProvider);
  }
}
