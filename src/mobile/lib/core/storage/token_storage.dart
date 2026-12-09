import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Abstraction for bearer token persistence so tests never hit platform channels.
abstract interface class TokenStorage {
  Future<String?> readToken();
  Future<void> writeToken(String token);
  Future<String?> readTokenApiBaseUrl();
  Future<void> writeTokenApiBaseUrl(String? apiBaseUrl);
  Future<void> clearToken();
}

/// Secure Android Keystore-backed token storage.
class SecureTokenStorage implements TokenStorage {
  SecureTokenStorage({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(encryptedSharedPreferences: true),
          );

  static const String _tokenKey = 'gradtrack_access_token';
  static const String _tokenApiBaseUrlKey =
      'gradtrack_access_token_api_base_url';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> readToken() => _storage.read(key: _tokenKey);

  @override
  Future<void> writeToken(String token) =>
      _storage.write(key: _tokenKey, value: token);

  @override
  Future<String?> readTokenApiBaseUrl() =>
      _storage.read(key: _tokenApiBaseUrlKey);

  @override
  Future<void> writeTokenApiBaseUrl(String? apiBaseUrl) async {
    if (apiBaseUrl == null || apiBaseUrl.trim().isEmpty) {
      await _storage.delete(key: _tokenApiBaseUrlKey);
    } else {
      await _storage.write(key: _tokenApiBaseUrlKey, value: apiBaseUrl);
    }
  }

  @override
  Future<void> clearToken() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _tokenApiBaseUrlKey);
  }
}

/// In-memory token storage for unit and widget tests.
class MemoryTokenStorage implements TokenStorage {
  String? _token;
  String? _apiBaseUrl;

  @override
  Future<String?> readToken() async => _token;

  @override
  Future<void> writeToken(String token) async {
    _token = token;
  }

  @override
  Future<String?> readTokenApiBaseUrl() async => _apiBaseUrl;

  @override
  Future<void> writeTokenApiBaseUrl(String? apiBaseUrl) async {
    _apiBaseUrl = apiBaseUrl;
  }

  @override
  Future<void> clearToken() async {
    _token = null;
    _apiBaseUrl = null;
  }
}
