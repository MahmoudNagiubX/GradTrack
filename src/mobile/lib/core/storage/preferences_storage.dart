import 'package:shared_preferences/shared_preferences.dart';

/// Non-sensitive local preferences (onboarding completion, dev server URL override).
abstract interface class PreferencesStorage {
  Future<bool> hasCompletedOnboarding();
  Future<void> setCompletedOnboarding(bool value);

  Future<String?> readApiBaseUrlOverride();
  Future<void> writeApiBaseUrlOverride(String? url);
}

class SharedPreferencesStorage implements PreferencesStorage {
  static const String _onboardingKey = 'gradtrack_onboarding_completed';
  static const String _apiBaseUrlKey = 'gradtrack_api_base_url_override';

  @override
  Future<bool> hasCompletedOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_onboardingKey) ?? false;
  }

  @override
  Future<void> setCompletedOnboarding(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onboardingKey, value);
  }

  @override
  Future<String?> readApiBaseUrlOverride() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_apiBaseUrlKey);
  }

  @override
  Future<void> writeApiBaseUrlOverride(String? url) async {
    final prefs = await SharedPreferences.getInstance();
    if (url == null || url.trim().isEmpty) {
      await prefs.remove(_apiBaseUrlKey);
    } else {
      await prefs.setString(_apiBaseUrlKey, url.trim());
    }
  }
}

class MemoryPreferencesStorage implements PreferencesStorage {
  MemoryPreferencesStorage({
    this._onboardingCompleted = false,
    this._apiBaseUrlOverride,
  });

  bool _onboardingCompleted;
  String? _apiBaseUrlOverride;

  @override
  Future<bool> hasCompletedOnboarding() async => _onboardingCompleted;

  @override
  Future<void> setCompletedOnboarding(bool value) async {
    _onboardingCompleted = value;
  }

  @override
  Future<String?> readApiBaseUrlOverride() async => _apiBaseUrlOverride;

  @override
  Future<void> writeApiBaseUrlOverride(String? url) async {
    _apiBaseUrlOverride = url;
  }
}
