import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/providers.dart';

/// The team the token belongs to.
class Team {
  const Team(this.json);
  final Json json;
  String get name => json.str('name') ?? 'Team';
}

class TeamMember {
  const TeamMember(this.json);
  final Json json;
  String get name => json.str('name') ?? email;
  String get email => json.str('email') ?? '';

  /// Null when the token's owner may not manage members.
  bool? get twoStepLogin =>
      json.containsKey('two_factor_confirmed_at') ? json.str('two_factor_confirmed_at') != null : null;
}

class TeamRepository {
  const TeamRepository(this._api);
  final ApiClient _api;

  Future<Team> team() async => Team(await _api.getObject('/team'));
  Future<List<TeamMember>> members() async => [for (final j in await _api.getList('/team/members')) TeamMember(j)];
  Future<void> update(Map<String, Object?> changes) => _api.patch('/team', body: changes);
}

final teamRepositoryProvider = Provider((ref) => TeamRepository(ref.watch(apiProvider)));
final teamProvider = FutureProvider.autoDispose((ref) => ref.watch(teamRepositoryProvider).team());
final teamMembersProvider = FutureProvider.autoDispose((ref) => ref.watch(teamRepositoryProvider).members());
