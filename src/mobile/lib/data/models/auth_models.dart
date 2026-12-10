class AccessTokenResponse {
  const AccessTokenResponse({
    required this.accessToken,
    required this.tokenType,
    required this.expiresIn,
  });

  final String accessToken;
  final String tokenType;
  final int expiresIn;

  factory AccessTokenResponse.fromJson(Map<String, dynamic> json) {
    return AccessTokenResponse(
      accessToken: json['access_token'] as String,
      tokenType: (json['token_type'] as String?) ?? 'Bearer',
      expiresIn: (json['expires_in'] as num).toInt(),
    );
  }
}

class UserProfile {
  const UserProfile({
    required this.id,
    required this.email,
    required this.displayName,
    required this.systemRole,
    this.studentNumber,
    this.faculty,
    this.department,
    this.academicLevel,
    this.bio,
    this.hasAvatar = false,
  });

  final String id;
  final String email;
  final String displayName;
  final String systemRole;
  final String? studentNumber;
  final String? faculty;
  final String? department;
  final String? academicLevel;
  final String? bio;
  final bool hasAvatar;

  bool get isStudent => systemRole == 'student';
  bool get isSupervisor => systemRole == 'supervisor';
  bool get isSupportedAccount => isStudent || isSupervisor;

  String get firstName {
    final trimmed = displayName.trim();
    if (trimmed.isEmpty) return 'there';
    return trimmed.split(RegExp(r'\s+')).first;
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String,
      email: json['email'] as String,
      displayName: json['display_name'] as String,
      systemRole: json['system_role'] as String,
      studentNumber: json['student_number'] as String?,
      faculty: json['faculty'] as String?,
      department: json['department'] as String?,
      academicLevel: json['academic_level'] as String?,
      bio: json['bio'] as String?,
      hasAvatar: (json['has_avatar'] as bool?) ?? false,
    );
  }
}

class UserProfileUpdate {
  const UserProfileUpdate({
    this.displayName,
    this.studentNumber,
    this.faculty,
    this.department,
    this.academicLevel,
    this.bio,
  });

  final String? displayName;
  final String? studentNumber;
  final String? faculty;
  final String? department;
  final String? academicLevel;
  final String? bio;

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{};
    if (displayName != null) map['display_name'] = displayName!.trim();
    if (studentNumber != null) {
      final v = studentNumber!.trim();
      map['student_number'] = v.isEmpty ? null : v;
    }
    if (faculty != null) {
      final v = faculty!.trim();
      map['faculty'] = v.isEmpty ? null : v;
    }
    if (department != null) {
      final v = department!.trim();
      map['department'] = v.isEmpty ? null : v;
    }
    if (academicLevel != null) {
      final v = academicLevel!.trim();
      map['academic_level'] = v.isEmpty ? null : v;
    }
    if (bio != null) {
      final v = bio!.trim();
      map['bio'] = v.isEmpty ? null : v;
    }
    return map;
  }
}

/// Assisted pre-registration suggestions returned by `POST /auth/university-id/scan`.
///
/// Field confidence values represent raw uninterpreted OCR engine evidence only;
/// students must review and confirm values before registration.
class UniversityIdOcrResult {
  const UniversityIdOcrResult({
    this.suggestedFullName,
    this.suggestedStudentNumber,
    this.fullNameConfidence,
    this.studentNumberConfidence,
    required this.manualEntryRequired,
    required this.message,
  });

  final String? suggestedFullName;
  final String? suggestedStudentNumber;
  final double? fullNameConfidence;
  final double? studentNumberConfidence;
  final bool manualEntryRequired;
  final String message;

  bool get hasAnySuggestion =>
      (suggestedFullName != null && suggestedFullName!.trim().isNotEmpty) ||
      (suggestedStudentNumber != null &&
          suggestedStudentNumber!.trim().isNotEmpty);

  factory UniversityIdOcrResult.fromJson(Map<String, dynamic> json) {
    final rawName = json['suggested_full_name'] as String?;
    final rawNumber = json['suggested_student_number'] as String?;
    return UniversityIdOcrResult(
      suggestedFullName: rawName == null || rawName.trim().isEmpty
          ? null
          : rawName.trim(),
      suggestedStudentNumber: rawNumber == null || rawNumber.trim().isEmpty
          ? null
          : rawNumber.trim(),
      fullNameConfidence: (json['full_name_confidence'] as num?)?.toDouble(),
      studentNumberConfidence: (json['student_number_confidence'] as num?)
          ?.toDouble(),
      manualEntryRequired: (json['manual_entry_required'] as bool?) ?? false,
      message: (json['message'] as String?)?.trim() ?? '',
    );
  }
}
