import 'dart:typed_data';

import '../../core/network/api_client.dart';
import '../models/auth_models.dart';

class AuthRepository {
  const AuthRepository(this._client);

  static const Duration _coldStartTimeout = Duration(seconds: 90);

  static const int maxOcrUploadBytes = 5 * 1024 * 1024;
  static const List<String> supportedOcrExtensions = <String>[
    'jpg',
    'jpeg',
    'png',
    'webp',
  ];

  /// Maps a file extension or filename to a backend-supported OCR MIME type.
  static String? ocrMediaTypeForExtension(String? extensionOrFilename) {
    if (extensionOrFilename == null) return null;
    final cleaned = extensionOrFilename.trim().toLowerCase();
    if (cleaned.isEmpty) return null;
    final ext = cleaned.contains('.') ? cleaned.split('.').last : cleaned;
    switch (ext) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      default:
        return null;
    }
  }

  final ApiClient _client;

  Future<UniversityIdOcrResult> scanUniversityId({
    required String filename,
    required List<int> bytes,
    required String contentType,
  }) async {
    final json = await _client.postMultipartFile(
      '/auth/university-id/scan',
      fieldName: 'image',
      filename: filename,
      bytes: bytes,
      contentType: contentType,
      allowUnauthorizedCallback: false,
    );
    return UniversityIdOcrResult.fromJson(json as Map<String, dynamic>);
  }

  Future<bool> checkHealth() async {
    return checkHealthAt(_client.baseUrl);
  }

  Future<bool> checkHealthAt(String baseUrl) async {
    final json = await _client.getJsonAtBaseUrl(baseUrl, '/health');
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
      timeout: _coldStartTimeout,
    );
    return UserProfile.fromJson(json as Map<String, dynamic>);
  }

  Future<UserProfile> registerSupervisor({
    required String email,
    required String displayName,
    required String password,
    required String accessCode,
  }) async {
    final json = await _client.postJson(
      '/auth/register/supervisor',
      body: {
        'email': email.trim().toLowerCase(),
        'display_name': displayName.trim(),
        'password': password,
        'access_code': accessCode,
      },
      allowUnauthorizedCallback: false,
      timeout: _coldStartTimeout,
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
      timeout: _coldStartTimeout,
    );
    return AccessTokenResponse.fromJson(json as Map<String, dynamic>);
  }

  Future<UserProfile> fetchMe({bool allowUnauthorizedCallback = true}) async {
    final json = await _client.getJson(
      '/auth/me',
      allowUnauthorizedCallback: allowUnauthorizedCallback,
      timeout: _coldStartTimeout,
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
