import '../../core/network/api_client.dart';
import '../models/team_models.dart';

class TeamRepository {
  const TeamRepository(this._client);

  final ApiClient _client;

  Future<List<Team>> listTeams() async {
    final json = await _client.getJson('/teams');
    final list = json as List<dynamic>;
    return list.map((e) => Team.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<Team> createTeam(String name) async {
    final json = await _client.postJson('/teams', body: {'name': name.trim()});
    return Team.fromJson(json as Map<String, dynamic>);
  }

  Future<Team> getTeam(String teamId) async {
    final json = await _client.getJson('/teams/$teamId');
    return Team.fromJson(json as Map<String, dynamic>);
  }

  Future<TeamMember> addTeamMember({
    required String teamId,
    required String userId,
  }) async {
    final json = await _client.postJson(
      '/teams/$teamId/members',
      body: {'user_id': userId.trim()},
    );
    return TeamMember.fromJson(json as Map<String, dynamic>);
  }

  Future<TeamMemberProfile> getMemberProfile({
    required String teamId,
    required String userId,
  }) async {
    final json = await _client.getJson(
      '/teams/$teamId/members/$userId/profile',
    );
    return TeamMemberProfile.fromJson(json as Map<String, dynamic>);
  }
}
