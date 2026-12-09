import 'package:flutter/foundation.dart';

/// Configuration for the GradTrack FastAPI backend connection.
///
/// Production builds use the hosted API automatically. Development builds may
/// select another server with `--dart-define=GRADTRACK_API_BASE_URL=...`.
class AppConfig {
  const AppConfig({
    required this.apiBaseUrl,
    this.allowRuntimeApiUrlOverride = true,
  });

  static const String productionApiBaseUrl =
      'https://gradtrack-api-vy96.onrender.com';

  static const String envApiBaseUrl = String.fromEnvironment(
    'GRADTRACK_API_BASE_URL',
    defaultValue: productionApiBaseUrl,
  );

  final String apiBaseUrl;
  final bool allowRuntimeApiUrlOverride;

  factory AppConfig.fromEnvironment() {
    return AppConfig(
      apiBaseUrl: normalizeBaseUrl(envApiBaseUrl),
      allowRuntimeApiUrlOverride: bool.fromEnvironment(
        'GRADTRACK_ALLOW_RUNTIME_API_URL_OVERRIDE',
        defaultValue: kDebugMode,
      ),
    );
  }

  /// Normalizes a user- or build-supplied base URL, stripping trailing slashes.
  static String normalizeBaseUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return productionApiBaseUrl;
    return trimmed.replaceAll(RegExp(r'/+$'), '');
  }

  /// Validates an HTTP(S) server base URL without credentials or URL suffixes.
  static String? validateBaseUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return 'Enter the API base URL (for example https://api.example.com).';
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return 'Use a valid http:// or https:// URL with a host.';
    }
    return null;
  }
}
