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
import '../data/repositories/inventory_repository.dart';
import '../data/repositories/meeting_repository.dart';
import '../data/repositories/milestone_repository.dart';
import '../data/repositories/notification_repository.dart';
import '../data/repositories/progress_repository.dart';
import '../data/repositories/task_repository.dart';
import '../data/repositories/team_repository.dart';

enum SessionPhase {
  splash,
  onboarding,
  welcome,
  unauthenticated,
  needsTeam,
  onboardingComplete,
  unsupportedRole,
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
       _defaultApiBaseUrl = AppConfig.normalizeBaseUrl(
         initialConfig.apiBaseUrl,
       ),
       _allowRuntimeApiUrlOverride = initialConfig.allowRuntimeApiUrlOverride {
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
    meetingRepository = MeetingRepository(_apiClient);
    inventoryRepository = InventoryRepository(_apiClient);
  }

  final TokenStorage _tokenStorage;
  final PreferencesStorage _preferences;
  final String _defaultApiBaseUrl;
  final bool _allowRuntimeApiUrlOverride;
  late final ApiClient _apiClient;
  Future<void> _tokenStorageQueue = Future<void>.value();

  late final AuthRepository authRepository;
  late final TeamRepository teamRepository;
  late final MilestoneRepository milestoneRepository;
  late final TaskRepository taskRepository;
  late final ProgressRepository progressRepository;
  late final NotificationRepository notificationRepository;
  late final FocusRepository focusRepository;
  late final MeetingRepository meetingRepository;
  late final InventoryRepository inventoryRepository;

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
  bool _preferRegisterOnAuth = false;
  int _authEpoch = 0;
  int _serverChangeRequest = 0;

  SessionPhase get phase => _phase;
  UserProfile? get currentUser => _currentUser;
  List<Team> get teams => _teams;
  bool get onboardingCompleted => _onboardingCompleted;
  bool get isBootstrapping => _isBootstrapping;
  String? get bootstrapError => _bootstrapError;
  String get apiBaseUrl => _apiClient.baseUrl;
  bool get allowRuntimeApiUrlOverride => _allowRuntimeApiUrlOverride;
  Uint8List? get avatarBytes => _avatarBytes;
  bool get preferRegisterOnAuth => _preferRegisterOnAuth;
  int get authEpoch => _authEpoch;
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

  SessionPhase _resolveAuthenticatedPhase({bool celebrate = false}) {
    final user = _currentUser;
    if (user == null) {
      return _onboardingCompleted
          ? SessionPhase.welcome
          : SessionPhase.onboarding;
    }
    if (!user.isSupportedAccount) {
      return SessionPhase.unsupportedRole;
    }
    if (_teams.isEmpty) {
      return SessionPhase.needsTeam;
    }
    if (celebrate) {
      return SessionPhase.onboardingComplete;
    }
    return SessionPhase.ready;
  }

  /// Bootstraps saved preferences and validates any stored bearer token via `/auth/me`.
  Future<void> bootstrap({bool navigateWhenDone = true}) async {
    final startEpoch = _authEpoch;
    _isBootstrapping = true;
    _bootstrapError = null;
    notifyListeners();

    try {
      if (_allowRuntimeApiUrlOverride) {
        final urlOverride = await _preferences.readApiBaseUrlOverride();
        if (startEpoch != _authEpoch) return;
        if (urlOverride != null &&
            AppConfig.validateBaseUrl(urlOverride) == null) {
          _apiClient.updateBaseUrl(urlOverride);
        } else {
          _apiClient.updateBaseUrl(_defaultApiBaseUrl);
        }
      } else {
        _apiClient.updateBaseUrl(_defaultApiBaseUrl);
      }

      _onboardingCompleted = await _preferences.hasCompletedOnboarding();
      if (startEpoch != _authEpoch) return;
      var storedToken = await _tokenStorage.readToken();
      if (startEpoch != _authEpoch) return;

      if (storedToken != null && storedToken.isNotEmpty) {
        final tokenApiBaseUrl = await _tokenStorage.readTokenApiBaseUrl();
        if (startEpoch != _authEpoch) return;
        if (tokenApiBaseUrl == null ||
            AppConfig.normalizeBaseUrl(tokenApiBaseUrl) != _apiClient.baseUrl) {
          await _serializeTokenStorage(_tokenStorage.clearToken);
          if (startEpoch != _authEpoch) return;
          storedToken = null;
        }
      }

      if (storedToken != null && storedToken.isNotEmpty) {
        _accessToken = storedToken;
        try {
          final me = await authRepository.fetchMe(
            allowUnauthorizedCallback: false,
          );
          if (startEpoch != _authEpoch) return;

          final teams = me.isSupportedAccount
              ? await teamRepository.listTeams()
              : const <Team>[];
          if (startEpoch != _authEpoch) return;

          _currentUser = me;
          _teams = teams;
          if (_teams.isNotEmpty) {
            if (_selectedTeamId == null ||
                !_teams.any((t) => t.id == _selectedTeamId)) {
              _selectedTeamId = _teams.first.id;
            }
          } else {
            _selectedTeamId = null;
          }
          await _refreshAvatarSilently(expectedAuthEpoch: startEpoch);
          if (startEpoch != _authEpoch) return;

          _authEpoch++;
          if (navigateWhenDone) {
            _phase = _resolveAuthenticatedPhase();
          }
        } on ApiException catch (e) {
          if (startEpoch != _authEpoch) return;
          if (e.isUnauthorized) {
            await _clearSessionData();
            if (navigateWhenDone) {
              _phase = _onboardingCompleted
                  ? SessionPhase.welcome
                  : SessionPhase.onboarding;
            }
          } else {
            _bootstrapError = e.message;
          }
        }
      } else if (navigateWhenDone) {
        _phase = _onboardingCompleted
            ? SessionPhase.welcome
            : SessionPhase.onboarding;
      }
    } finally {
      _isBootstrapping = false;
      notifyListeners();
    }
  }

  void proceedFromSplash() {
    _phase = _resolveAuthenticatedPhase();
    notifyListeners();
  }

  Future<void> completeOnboarding() async {
    _onboardingCompleted = true;
    await _preferences.setCompletedOnboarding(true);
    _preferRegisterOnAuth = false;
    _phase = SessionPhase.welcome;
    notifyListeners();
  }

  void openOnboarding() {
    _phase = SessionPhase.onboarding;
    notifyListeners();
  }

  void openWelcome() {
    _phase = SessionPhase.welcome;
    notifyListeners();
  }

  void openAuth({bool register = false}) {
    _preferRegisterOnAuth = register;
    _phase = SessionPhase.unauthenticated;
    notifyListeners();
  }

  Future<void> signIn({required String email, required String password}) async {
    if (_accessToken != null || _currentUser != null || _teams.isNotEmpty) {
      await _clearSessionData();
      notifyListeners();
    }
    _bootstrapError = null;
    final requestEpoch = ++_authEpoch;
    notifyListeners();

    try {
      final tokenResp = await authRepository.login(
        email: email,
        password: password,
      );
      if (requestEpoch != _authEpoch) return;

      _accessToken = tokenResp.accessToken;
      await _serializeTokenStorage(() async {
        if (requestEpoch == _authEpoch) {
          await _tokenStorage.writeToken(tokenResp.accessToken);
          await _tokenStorage.writeTokenApiBaseUrl(_apiClient.baseUrl);
        }
      });
      if (requestEpoch != _authEpoch) return;

      final me = await authRepository.fetchMe();
      if (requestEpoch != _authEpoch) return;
      final teams = me.isSupportedAccount
          ? await teamRepository.listTeams()
          : const <Team>[];
      if (requestEpoch != _authEpoch) return;

      _currentUser = me;
      _teams = teams;
      _selectedTeamId = _teams.isNotEmpty ? _teams.first.id : null;
      await _refreshAvatarSilently(expectedAuthEpoch: requestEpoch);
      if (requestEpoch != _authEpoch) return;

      _onboardingCompleted = true;
      await _preferences.setCompletedOnboarding(true);
      if (requestEpoch != _authEpoch) return;

      final celebrate = _freshRegistrationCelebrationPending;
      _freshRegistrationCelebrationPending = false;
      _phase = _resolveAuthenticatedPhase(celebrate: celebrate);
      notifyListeners();
    } catch (_) {
      if (requestEpoch != _authEpoch) return;
      await _clearSessionData();
      _phase = SessionPhase.unauthenticated;
      notifyListeners();
      rethrow;
    }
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

  Future<void> registerSupervisor({
    required String email,
    required String displayName,
    required String password,
    required String accessCode,
  }) async {
    await authRepository.registerSupervisor(
      email: email,
      displayName: displayName,
      password: password,
      accessCode: accessCode,
    );
    _freshRegistrationCelebrationPending = false;
    await signIn(email: email, password: password);
  }

  Future<Team> createTeam(String name) async {
    if (_currentUser?.isStudent != true) {
      throw const ApiException(message: 'Only students can create a team.');
    }
    final startEpoch = _authEpoch;
    final team = await teamRepository.createTeam(name);
    if (startEpoch != _authEpoch) return team;
    _teams = [..._teams, team];
    _selectedTeamId = team.id;
    final celebrate = _freshRegistrationCelebrationPending;
    _freshRegistrationCelebrationPending = false;
    _phase = _resolveAuthenticatedPhase(celebrate: celebrate);
    notifyListeners();
    return team;
  }

  void enterWorkspaceAfterCelebration() {
    _freshRegistrationCelebrationPending = false;
    _phase = _resolveAuthenticatedPhase();
    notifyListeners();
  }

  Future<void> refreshTeams() async {
    final user = _currentUser;
    if (user == null || !user.isSupportedAccount) return;
    final startEpoch = _authEpoch;
    final teams = await teamRepository.listTeams();
    if (startEpoch != _authEpoch) return;
    _teams = teams;
    if (_teams.isEmpty) {
      _selectedTeamId = null;
    } else if (_selectedTeamId == null ||
        !_teams.any((t) => t.id == _selectedTeamId)) {
      _selectedTeamId = _teams.first.id;
    }
    if (_teams.isNotEmpty && _phase == SessionPhase.needsTeam) {
      _phase = SessionPhase.ready;
    }
    notifyListeners();
  }

  Future<Team> redeemTeamInvitation(String code) async {
    final user = _currentUser;
    if (user == null || !user.isSupportedAccount) {
      throw const ApiException(message: 'Sign in to join a team.');
    }
    final startEpoch = _authEpoch;
    final joined = await teamRepository.redeemInvitation(code);
    if (startEpoch != _authEpoch) return joined;
    await refreshTeams();
    if (startEpoch == _authEpoch) {
      _selectedTeamId = joined.id;
      _phase = _resolveAuthenticatedPhase();
      notifyListeners();
    }
    return joined;
  }

  Future<TeamInvitation> createTeamInvitation(String role) async {
    final team = selectedTeam;
    if (team == null || !isCurrentUserTeamLeader) {
      throw const ApiException(
        message: 'Only the team leader can invite members.',
      );
    }
    return teamRepository.createInvitation(teamId: team.id, role: role);
  }

  void selectTeam(String teamId) {
    if (_selectedTeamId == teamId) return;
    if (_teams.any((t) => t.id == teamId)) {
      _selectedTeamId = teamId;
      notifyListeners();
    }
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

  Future<void> _refreshAvatarSilently({int? expectedAuthEpoch}) async {
    final userId = _currentUser?.id;
    if (_currentUser?.hasAvatar != true) {
      _avatarBytes = null;
      return;
    }
    try {
      final avatarBytes = await authRepository.fetchMyAvatarBytes();
      if (_currentUser?.id != userId ||
          (expectedAuthEpoch != null && expectedAuthEpoch != _authEpoch)) {
        return;
      }
      _avatarBytes = avatarBytes;
    } catch (_) {
      if (_currentUser?.id == userId &&
          (expectedAuthEpoch == null || expectedAuthEpoch == _authEpoch)) {
        _avatarBytes = null;
      }
    }
  }

  Future<void> _serializeTokenStorage(Future<void> Function() operation) {
    final queued = _tokenStorageQueue.then<void>((_) => operation());
    _tokenStorageQueue = queued.then<void>((_) {}, onError: (Object _) {});
    return queued;
  }

  Future<void> updateApiBaseUrl(String? rawUrl) async {
    if (!_allowRuntimeApiUrlOverride) {
      throw const ApiException(
        message: 'Server settings are disabled in this build.',
      );
    }

    final requested = rawUrl == null || rawUrl.trim().isEmpty
        ? _defaultApiBaseUrl
        : rawUrl.trim();
    final validation = AppConfig.validateBaseUrl(requested);
    if (validation != null) {
      throw ApiException(message: validation, statusCode: 400);
    }
    final normalized = AppConfig.normalizeBaseUrl(requested);
    if (normalized == _apiClient.baseUrl) {
      await _preferences.writeApiBaseUrlOverride(
        normalized == _defaultApiBaseUrl ? null : normalized,
      );
      return;
    }

    final requestId = ++_serverChangeRequest;
    final authEpoch = _authEpoch;
    final previousBaseUrl = _apiClient.baseUrl;
    final healthy = await authRepository.checkHealthAt(normalized);
    if (!healthy) {
      throw const ApiException(
        message: 'The selected server did not return a healthy response.',
        isNetworkError: true,
      );
    }
    if (requestId != _serverChangeRequest ||
        authEpoch != _authEpoch ||
        previousBaseUrl != _apiClient.baseUrl) {
      throw const ApiException(
        message: 'Server settings changed while the connection was checked.',
      );
    }

    final preferRegister = _preferRegisterOnAuth;
    try {
      await _clearSessionData();
      _preferRegisterOnAuth = preferRegister;
      await _preferences.writeApiBaseUrlOverride(
        normalized == _defaultApiBaseUrl ? null : normalized,
      );
    } catch (_) {
      _phase = SessionPhase.unauthenticated;
      notifyListeners();
      rethrow;
    }
    _apiClient.updateBaseUrl(normalized);
    _bootstrapError = null;
    _phase = SessionPhase.unauthenticated;
    notifyListeners();
  }

  Future<bool> checkServerHealth() {
    return authRepository.checkHealth();
  }

  Future<bool> checkServerHealthAt(String baseUrl) {
    return authRepository.checkHealthAt(baseUrl);
  }

  Future<void> signOut() async {
    await _clearSessionData();
    _bootstrapError = null;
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
    _authEpoch++;
    _accessToken = null;
    _currentUser = null;
    _teams = const [];
    _selectedTeamId = null;
    _avatarBytes = null;
    _freshRegistrationCelebrationPending = false;
    _preferRegisterOnAuth = false;
    await _serializeTokenStorage(_tokenStorage.clearToken);
  }
}
