/// Configuration for the GradTrack FastAPI backend connection.
///
/// Pass a custom URL at build/run time with:
/// `flutter run --dart-define=GRADTRACK_API_BASE_URL=http://10.0.2.2:8000`
/// For a physical Samsung Galaxy A54 over USB with `adb reverse tcp:8000 tcp:8000`,
/// the default `http://127.0.0.1:8000` reaches the local FastAPI server.
class AppConfig {
  const AppConfig({required this.apiBaseUrl});

  static const String envApiBaseUrl = String.fromEnvironment(
    'GRADTRACK_API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8000',
  );

  final String apiBaseUrl;

  factory AppConfig.fromEnvironment() {
    return AppConfig(apiBaseUrl: normalizeBaseUrl(envApiBaseUrl));
  }

  /// Normalizes a user- or build-supplied base URL, stripping trailing slashes.
  static String normalizeBaseUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return 'http://127.0.0.1:8000';
    }
    return trimmed.replaceAll(RegExp(r'/+$'), '');
  }

  /// Validates that the URL is an HTTP or HTTPS origin with a host.
  static String? validateBaseUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return 'Enter the API base URL (for example http://127.0.0.1:8000).';
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      return 'Use a valid http:// or https:// URL with a host.';
    }
    return null;
  }
}
