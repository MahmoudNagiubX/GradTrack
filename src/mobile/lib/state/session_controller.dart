import 'package:flutter/foundation.dart';

import '../core/config/app_config.dart';
import '../core/network/api_client.dart';
import '../core/network/api_error.dart';
import '../core/storage/preferences_storage.dart';
import '../core/storage/token_storage.dart';
import '../data/models/auth_models.dart';
import '../data/models/team_models.dart';
import '../data/repositories/auth_repository.dart';
import '../data/repositories/focus_repository.dart';
import '../data/repositories/milestone_repository.dart';
import '../data/repositories/notification_repository.dart';
import '../data/repositories/progress_repository.dart';
import '../data/repositories/task_repository.dart';
import '../data/repositories/team_repository.dart';

enum SessionPhase {
  splash,
  onboarding,
  unauthenticated,
  needsTeam,
  onboardingComplete,
  ready,
}

/// Manages authentication, bearer token lifecycle, active user, and team selection.
class SessionController extends ChangeNotifier {
  SessionController({
    required AppConfig initialConfig,
    required this._tokenStorage,
    required PreferencesStorage preferencesStorage,
    ApiClient? apiClient,
  }) : _preferences = preferencesStorage,
       _defaultApiBaseUrl = initialConfig.apiBaseUrl {
    _apiClient =
        apiClient ??
        ApiClient(
          baseUrl: initialConfig.apiBaseUrl,
          tokenProvider: () => _accessToken,
          onUnauthorized: handleUnauthorized,
        );
    authRepository = AuthRepository(_apiClient);
    teamRepository = TeamRepository(_apiClient);
    milestoneRepository = MilestoneRepository(_apiClient);
    taskRepository = TaskRepository(_apiClient);
    progressRepository = ProgressRepository(_apiClient);
    notificationRepository = NotificationRepository(_apiClient);
    focusRepository = FocusRepository(_apiClient);
  }

  final TokenStorage _tokenStorage;
  final PreferencesStorage _preferences;
  final String _defaultApiBaseUrl;
  late final ApiClient _apiClient;

  late final AuthRepository authRepository;
  late final TeamRepository teamRepository;
  late final MilestoneRepository milestoneRepository;
  late final TaskRepository taskRepository;
  late final ProgressRepository progressRepository;
  late final NotificationRepository notificationRepository;
  late final FocusRepository focusRepository;

  SessionPhase _phase = SessionPhase.splash;
  String? _accessToken;
  UserProfile? _currentUser;
  List<Team> _teams = const [];
  String? _selectedTeamId;
  bool _onboardingCompleted = false;
  bool _isBootstrapping = false;
  String? _bootstrapError;
  Uint8List? _avatarBytes;
  bool _freshRegistrationCelebrationPending = false;

  SessionPhase get phase => _phase;
  UserProfile? get currentUser => _currentUser;
  List<Team> get teams => _teams;
  bool get onboardingCompleted => _onboardingCompleted;
  bool get isBootstrapping => _isBootstrapping;
  String? get bootstrapError => _bootstrapError;
  String get apiBaseUrl => _apiClient.baseUrl;
  Uint8List? get avatarBytes => _avatarBytes;
  bool get isAuthenticated => _accessToken != null && _currentUser != null;

  Team? get selectedTeam {
    if (_teams.isEmpty) return null;
    if (_selectedTeamId != null) {
      for (final team in _teams) {
        if (team.id == _selectedTeamId) return team;
      }
    }
    return _teams.first;
  }

  bool get isCurrentUserTeamLeader {
    final user = _currentUser;
    final team = selectedTeam;
    if (user == null || team == null) return false;
    return team.isLeaderForUser(user.id);
  }

  bool get isCurrentUserTeamMember {
    final user = _currentUser;
    final team = selectedTeam;
    if (user == null || team == null) return false;
    return team.isMemberForUser(user.id);
  }

  /// Bootstraps saved preferences and validates any stored bearer token via `/auth/me`.
  Future<void> bootstrap({bool navigateWhenDone = true}) async {
    _isBootstrapping = true;
    _bootstrapError = null;
    notifyListeners();

    try {
      final urlOverride = await _preferences.readApiBaseUrlOverride();
      if (urlOverride != null &&
          AppConfig.validateBaseUrl(urlOverride) == null) {
        _apiClient.updateBaseUrl(urlOverride);
      } else {
        _apiClient.updateBaseUrl(_defaultApiBaseUrl);
      }

      _onboardingCompleted = await _preferences.hasCompletedOnboarding();
      final storedToken = await _tokenStorage.readToken();

      if (storedToken != null && storedToken.isNotEmpty) {
        _accessToken = storedToken;
        try {
          _currentUser = await authRepository.fetchMe(
            allowUnauthorizedCallback: false,
          );
          _teams = await teamRepository.listTeams();
          if (_teams.isNotEmpty) {
            _selectedTeamId ??= _teams.first.id;
          }
          await _refreshAvatarSilently();
          if (navigateWhenDone) {
            _phase = _teams.isEmpty && (_currentUser?.isStudent ?? false)
                ? SessionPhase.needsTeam
                : SessionPhase.ready;
          }
        } on ApiException catch (e) {
          if (e.isUnauthorized) {
            await _clearSessionData();
            if (navigateWhenDone) {
              _phase = _onboardingCompleted
                  ? SessionPhase.unauthenticated
                  : SessionPhase.onboarding;
            }
          } else {
            _bootstrapError = e.message;
          }
        }
      } else if (navigateWhenDone) {
        _phase = _onboardingCompleted
            ? SessionPhase.unauthenticated
            : SessionPhase.onboarding;
      }
    } finally {
      _isBootstrapping = false;
      notifyListeners();
    }
  }

  void proceedFromSplash() {
    if (_accessToken != null && _currentUser != null) {
      _phase = _teams.isEmpty && _currentUser!.isStudent
          ? SessionPhase.needsTeam
          : SessionPhase.ready;
    } else {
      _phase = _onboardingCompleted
          ? SessionPhase.unauthenticated
          : SessionPhase.onboarding;
    }
    notifyListeners();
  }

  Future<void> completeOnboarding() async {
    _onboardingCompleted = true;
    await _preferences.setCompletedOnboarding(true);
    _phase = SessionPhase.unauthenticated;
    notifyListeners();
  }

  void openOnboarding() {
    _phase = SessionPhase.onboarding;
    notifyListeners();
  }

  Future<void> signIn({required String email, required String password}) async {
    final tokenResp = await authRepository.login(
      email: email,
      password: password,
    );
    _accessToken = tokenResp.accessToken;
    await _tokenStorage.writeToken(tokenResp.accessToken);
    _currentUser = await authRepository.fetchMe();
    _teams = await teamRepository.listTeams();
    _selectedTeamId = _teams.isNotEmpty ? _teams.first.id : null;
    await _refreshAvatarSilently();
    _onboardingCompleted = true;
    await _preferences.setCompletedOnboarding(true);

    if (_teams.isEmpty && _currentUser!.isStudent) {
      _phase = SessionPhase.needsTeam;
    } else if (_freshRegistrationCelebrationPending) {
      _freshRegistrationCelebrationPending = false;
      _phase = SessionPhase.onboardingComplete;
    } else {
      _phase = SessionPhase.ready;
    }
    notifyListeners();
  }

  Future<void> register({
    required String email,
    required String displayName,
    required String password,
    String? studentNumber,
  }) async {
    await authRepository.register(
      email: email,
      displayName: displayName,
      password: password,
      studentNumber: studentNumber,
    );
    _freshRegistrationCelebrationPending = true;
    await signIn(email: email, password: password);
  }

  Future<Team> createTeam(String name) async {
    final team = await teamRepository.createTeam(name);
    _teams = [..._teams, team];
    _selectedTeamId = team.id;
    _phase = _freshRegistrationCelebrationPending
        ? SessionPhase.onboardingComplete
        : SessionPhase.ready;
    _freshRegistrationCelebrationPending = false;
    notifyListeners();
    return team;
  }

  void enterWorkspaceAfterCelebration() {
    _freshRegistrationCelebrationPending = false;
    _phase = _teams.isEmpty && (_currentUser?.isStudent ?? false)
        ? SessionPhase.needsTeam
        : SessionPhase.ready;
    notifyListeners();
  }

  Future<void> refreshTeams() async {
    _teams = await teamRepository.listTeams();
    if (_teams.isNotEmpty &&
        (_selectedTeamId == null ||
            !_teams.any((t) => t.id == _selectedTeamId))) {
      _selectedTeamId = _teams.first.id;
    }
    if (_teams.isNotEmpty && _phase == SessionPhase.needsTeam) {
      _phase = SessionPhase.ready;
    }
    notifyListeners();
  }

  void selectTeam(String teamId) {
    if (_teams.any((t) => t.id == teamId)) {
      _selectedTeamId = teamId;
      notifyListeners();
    }
  }

  Future<TeamMember> addMemberToSelectedTeam(String userId) async {
    final team = selectedTeam;
    if (team == null) {
      throw const ApiException(message: 'Select a team first.');
    }
    final member = await teamRepository.addTeamMember(
      teamId: team.id,
      userId: userId,
    );
    await refreshTeams();
    return member;
  }

  Future<UserProfile> updateProfile(UserProfileUpdate update) async {
    final updated = await authRepository.updateProfile(update);
    _currentUser = updated;
    notifyListeners();
    return updated;
  }

  Future<UserProfile> uploadAvatar({
    required String filename,
    required List<int> bytes,
  }) async {
    final updated = await authRepository.uploadAvatar(
      filename: filename,
      bytes: bytes,
    );
    _currentUser = updated;
    await _refreshAvatarSilently();
    notifyListeners();
    return updated;
  }

  Future<void> deleteAvatar() async {
    await authRepository.deleteAvatar();
    if (_currentUser != null) {
      _currentUser = UserProfile(
        id: _currentUser!.id,
        email: _currentUser!.email,
        displayName: _currentUser!.displayName,
        systemRole: _currentUser!.systemRole,
        studentNumber: _currentUser!.studentNumber,
        faculty: _currentUser!.faculty,
        department: _currentUser!.department,
        academicLevel: _currentUser!.academicLevel,
        bio: _currentUser!.bio,
        hasAvatar: false,
      );
    }
    _avatarBytes = null;
    notifyListeners();
  }

  Future<void> _refreshAvatarSilently() async {
    if (_currentUser?.hasAvatar != true) {
      _avatarBytes = null;
      return;
    }
    try {
      _avatarBytes = await authRepository.fetchMyAvatarBytes();
    } catch (_) {
      _avatarBytes = null;
    }
  }

  Future<void> updateApiBaseUrl(String? rawUrl) async {
    if (rawUrl == null || rawUrl.trim().isEmpty) {
      await _preferences.writeApiBaseUrlOverride(null);
      _apiClient.updateBaseUrl(_defaultApiBaseUrl);
    } else {
      final normalized = AppConfig.normalizeBaseUrl(rawUrl);
      await _preferences.writeApiBaseUrlOverride(normalized);
      _apiClient.updateBaseUrl(normalized);
    }
    notifyListeners();
  }

  Future<bool> checkServerHealth() {
    return authRepository.checkHealth();
  }

  Future<void> signOut() async {
    await _clearSessionData();
    _phase = SessionPhase.unauthenticated;
    notifyListeners();
  }

  Future<void> handleUnauthorized() async {
    if (_accessToken == null && _currentUser == null) return;
    await _clearSessionData();
    _bootstrapError = 'Session expired. Please sign in again.';
    _phase = SessionPhase.unauthenticated;
    notifyListeners();
  }

  Future<void> _clearSessionData() async {
    _accessToken = null;
    _currentUser = null;
    _teams = const [];
    _selectedTeamId = null;
    _avatarBytes = null;
    _freshRegistrationCelebrationPending = false;
    await _tokenStorage.clearToken();
  }
}
