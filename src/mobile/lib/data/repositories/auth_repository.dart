import 'dart:typed_data';

import '../../core/network/api_client.dart';
import '../models/auth_models.dart';

class AuthRepository {
  const AuthRepository(this._client);

  final ApiClient _client;

  Future<bool> checkHealth() async {
    final json = await _client.getJson(
      '/health',
      allowUnauthorizedCallback: false,
    );
    return json is Map<String, dynamic> && json['status'] == 'ok';
  }

  Future<UserProfile> register({
    required String email,
    required String displayName,
    required String password,
    String? studentNumber,
  }) async {
    final payload = <String, dynamic>{
      'email': email.trim().toLowerCase(),
      'display_name': displayName.trim(),
      'password': password, // Preserved verbatim per backend policy.
    };
    if (studentNumber != null && studentNumber.trim().isNotEmpty) {
      payload['student_number'] = studentNumber.trim();
    }
    final json = await _client.postJson(
      '/auth/register',
      body: payload,
      allowUnauthorizedCallback: false,
    );
    return UserProfile.fromJson(json as Map<String, dynamic>);
  }

  Future<AccessTokenResponse> login({
    required String email,
    required String password,
  }) async {
    final json = await _client.postJson(
      '/auth/login',
      body: {
        'email': email.trim().toLowerCase(),
        'password': password, // Preserved verbatim per backend policy.
      },
      allowUnauthorizedCallback: false,
    );
    return AccessTokenResponse.fromJson(json as Map<String, dynamic>);
  }

  Future<UserProfile> fetchMe({bool allowUnauthorizedCallback = true}) async {
    final json = await _client.getJson(
      '/auth/me',
      allowUnauthorizedCallback: allowUnauthorizedCallback,
    );
    return UserProfile.fromJson(json as Map<String, dynamic>);
  }

  Future<UserProfile> updateProfile(UserProfileUpdate update) async {
    final json = await _client.patchJson('/auth/me', body: update.toJson());
    return UserProfile.fromJson(json as Map<String, dynamic>);
  }

  Future<UserProfile> uploadAvatar({
    required String filename,
    required List<int> bytes,
  }) async {
    final json = await _client.postMultipartFile(
      '/auth/me/avatar',
      fieldName: 'file',
      filename: filename,
      bytes: bytes,
    );
    return UserProfile.fromJson(json as Map<String, dynamic>);
  }

  Future<void> deleteAvatar() async {
    await _client.delete('/auth/me/avatar');
  }

  Future<Uint8List?> fetchMyAvatarBytes() {
    return _client.getBytes('/auth/me/avatar');
  }
}
