import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';
import '../resource_ref.dart';

/// Whose variables: a resource's own, or ones shared by a team, project, environment or server.
@immutable
class EnvScope {
  const EnvScope._(this.path, {this.application = false, this.shared = false});

  EnvScope.resource(ResourceRef r) : this._('${r.api}/envs', application: r.kind == ResourceKind.application);
  const EnvScope.team() : this._('/team/envs', shared: true);
  const EnvScope.project(String uuid) : this._('/projects/$uuid/envs', shared: true);
  EnvScope.environment(String project, String environment)
    : this._('/projects/$project/environments/${Uri.encodeComponent(environment)}/envs', shared: true);
  const EnvScope.server(String uuid) : this._('/servers/$uuid/envs', shared: true);

  final String path;

  /// Only applications have preview variables and the build time and runtime flags.
  final bool application;

  /// Shared variables are addressed by number, and can be renamed.
  final bool shared;

  @override
  bool operator ==(Object other) => other is EnvScope && other.path == path;
  @override
  int get hashCode => path.hashCode;
}

class EnvVar {
  EnvVar(this.json);
  final Json json;

  /// A uuid, or a number for a shared variable.
  String get id => json.str('uuid') ?? json.str('id') ?? '';
  String get key => json.str('key') ?? '';
  String? get value => json['value']?.toString();
  String? get comment => json.str('comment');
  bool get preview => json.boolean('is_preview') ?? false;
  bool get literal => json.boolean('is_literal') ?? false;
  bool get multiline => json.boolean('is_multiline') ?? false;
  bool get buildtime => json.boolean('is_buildtime') ?? false;
  bool get runtime => json.boolean('is_runtime') ?? false;
  bool get required => json.boolean('is_required') ?? false;

  /// Coolify never sends a locked value again.
  bool get locked => json.boolean('is_shown_once') ?? false;
  bool get valueHidden => !json.containsKey('value');

  /// Coolify writes these itself, from the domains of a service.
  bool get managed => (json.boolean('is_coolify') ?? false) || RegExp('^SERVICE_(FQDN|URL|NAME)(_|\$)').hasMatch(key);

  /// Any generated variable. Leaving one out of the text never deletes it.
  bool get generated => managed || key.startsWith('SERVICE_');

  /// For example `team variable SUPPORT_EMAIL`, when the whole value is a reference.
  String? get reference {
    final m = RegExp(r'^\{\{\s*(team|project|environment|server|vault)\.([^}\s]+)\s*\}\}$').firstMatch(value ?? '');
    if (m == null) return null;
    return m[1] == 'vault' ? 'secret manager key ${m[2]}' : '${m[1]} variable ${m[2]}';
  }
}

String? checkEnvKey(Object? v) => RegExp(r'^[A-Za-z_][A-Za-z0-9_.-]*$').hasMatch('${v ?? ''}'.trim())
    ? null
    : 'Start with a letter or _, then use letters, numbers, dots, dashes and _.';

final envsProvider = FutureProvider.autoDispose.family<List<EnvVar>, EnvScope>(
  (ref, scope) async => [for (final j in await ref.watch(apiProvider).getList(scope.path)) EnvVar(j)],
);

final envRepositoryProvider = Provider<EnvRepository>((ref) => EnvRepository(ref.watch(apiProvider)));

class EnvRepository {
  const EnvRepository(this._api);
  final ApiClient _api;

  Future<void> create(EnvScope scope, Json values) => _api.post(scope.path, body: values);

  Future<void> update(EnvScope scope, EnvVar env, Json changes) => scope.shared
      ? _api.patch('${scope.path}/${env.id}', body: changes)
      : _api.patch(scope.path, body: {...changes, 'key': env.key, if (scope.application) 'is_preview': env.preview});

  Future<void> delete(EnvScope scope, EnvVar env) => _api.delete('${scope.path}/${env.id}');

  /// Adds and changes in one request. Coolify leaves out nothing else, so removing is separate.
  Future<void> bulk(EnvScope scope, List<Json> data) => _api.patch('${scope.path}/bulk', body: {'data': data});
}
