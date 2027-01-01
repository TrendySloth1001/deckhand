import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/envs.dart';
import 'data/secret_manager.dart';
import 'data/storages.dart';
import 'data/tags.dart';
import 'data/tasks.dart';
import 'resource_ref.dart';

/// Reloads what the sections show. For a resource screen's pull to refresh.
void refreshSections(WidgetRef ref, ResourceRef resource) {
  ref.invalidate(envsProvider(EnvScope.resource(resource)));
  ref.invalidate(secretSourceProvider(resource));
  ref.invalidate(storagesProvider(resource));
  ref.invalidate(tasksProvider(resource));
  ref.invalidate(resourceTagsProvider(resource));
  ref.invalidate(tagsProvider);
}
