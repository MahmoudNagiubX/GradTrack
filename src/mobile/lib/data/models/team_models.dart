class TeamMember {
  const TeamMember({
    required this.userId,
    required this.displayName,
    required this.role,
    this.hasAvatar = false,
  });

  final String userId;
  final String displayName;
  final String role; // 'member' | 'leader'
  final bool hasAvatar;

  bool get isLeader => role == 'leader';

  factory TeamMember.fromJson(Map<String, dynamic> json) {
    return TeamMember(
      userId: json['user_id'] as String,
      displayName: json['display_name'] as String,
      role: json['role'] as String,
      hasAvatar: (json['has_avatar'] as bool?) ?? false,
    );
  }
}

class Team {
  const Team({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.supervisorId,
    required this.members,
  });

  final String id;
  final String name;
  final DateTime createdAt;
  final String? supervisorId;
  final List<TeamMember> members;

  bool isLeaderForUser(String userId) {
    return members.any((m) => m.userId == userId && m.isLeader);
  }

  bool isMemberForUser(String userId) {
    return members.any((m) => m.userId == userId);
  }

  TeamMember? memberById(String userId) {
    for (final member in members) {
      if (member.userId == userId) return member;
    }
    return null;
  }

  factory Team.fromJson(Map<String, dynamic> json) {
    final rawMembers = (json['members'] as List<dynamic>?) ?? const [];
    return Team(
      id: json['id'] as String,
      name: json['name'] as String,
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
      supervisorId: json['supervisor_id'] as String?,
      members: rawMembers
          .map((e) => TeamMember.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class TeamMemberProfile {
  const TeamMemberProfile({
    required this.id,
    required this.displayName,
    required this.teamRole,
    this.faculty,
    this.department,
    this.academicLevel,
    this.bio,
    this.hasAvatar = false,
  });

  final String id;
  final String displayName;
  final String teamRole;
  final String? faculty;
  final String? department;
  final String? academicLevel;
  final String? bio;
  final bool hasAvatar;

  factory TeamMemberProfile.fromJson(Map<String, dynamic> json) {
    return TeamMemberProfile(
      id: json['id'] as String,
      displayName: json['display_name'] as String,
      teamRole: json['team_role'] as String,
      faculty: json['faculty'] as String?,
      department: json['department'] as String?,
      academicLevel: json['academic_level'] as String?,
      bio: json['bio'] as String?,
      hasAvatar: (json['has_avatar'] as bool?) ?? false,
    );
  }
}
