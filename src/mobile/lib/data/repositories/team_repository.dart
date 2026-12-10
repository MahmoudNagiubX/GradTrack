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

  Future<Team> redeemInvitation(String code) async {
    final json = await _client.postJson(
      '/teams/invitations/redeem',
      body: {'code': code.trim()},
    );
    return Team.fromJson(json as Map<String, dynamic>);
  }

  Future<TeamInvitation> createInvitation({
    required String teamId,
    required String role,
  }) async {
    final json = await _client.postJson(
      '/teams/$teamId/invitations',
      body: {'role': role},
    );
    return TeamInvitation.fromJson(json as Map<String, dynamic>);
  }

  Future<Team> getTeam(String teamId) async {
    final json = await _client.getJson('/teams/$teamId');
    return Team.fromJson(json as Map<String, dynamic>);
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

class TeamInvitation {
  const TeamInvitation({
    required this.code,
    required this.teamId,
    required this.role,
    required this.expiresAt,
  });

  final String code;
  final String teamId;
  final String role;
  final DateTime expiresAt;

  factory TeamInvitation.fromJson(Map<String, dynamic> json) => TeamInvitation(
    code: json['code'] as String,
    teamId: json['team_id'] as String,
    role: json['role'] as String,
    expiresAt: DateTime.parse(json['expires_at'] as String).toUtc(),
  );
}
