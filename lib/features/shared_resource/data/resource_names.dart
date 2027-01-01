import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../resource_ref.dart';

/// All resources of one kind, for pages that start from a choice of resource.
final resourceNamesProvider = FutureProvider.autoDispose.family<List<ResourceRef>, ResourceKind>((ref, kind) async {
  final all = [
    for (final j in await ref.watch(apiProvider).getList('/${kind.path}'))
      ResourceRef(kind: kind, uuid: j.str('uuid') ?? '', name: j.str('name') ?? ''),
  ];
  return all..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
});
