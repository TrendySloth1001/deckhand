import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../ui/ui.dart';
import '../data/envs.dart';
import '../resource_ref.dart';

typedef SharedEnv = ({String key, String reference});

/// Picks one of the shared variables this resource can use.
Future<SharedEnv?> pickSharedEnv(BuildContext context, WidgetRef ref, ResourceRef resource) async {
  final project = resource.projectUuid, environment = resource.environment, server = resource.serverUuid;
  final scopes = {
    'team': const EnvScope.team(),
    if (project != null) 'project': EnvScope.project(project),
    if (project != null && environment != null) 'environment': EnvScope.environment(project, environment),
    if (server != null) 'server': EnvScope.server(server),
  };
  final options = <Option<SharedEnv>>[];
  final ok = await runAction(context, () async {
    final lists = await Future.wait([for (final s in scopes.values) ref.read(envsProvider(s).future)]);
    for (final (i, name) in scopes.keys.indexed) {
      for (final e in lists[i]) {
        options.add(Option((key: e.key, reference: '{{$name.${e.key}}}'), e.key, help: 'Shared by the $name'));
      }
    }
  });
  if (!ok || !context.mounted) return null;
  if (options.isEmpty) {
    toast(context, 'There are no shared variables yet. Add them under More, Shared variables.');
    return null;
  }
  return (await pickOption<SharedEnv>(context, title: 'Shared variables', options: options))?.value;
}
