import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gradtrack_mobile/app.dart';
import 'package:gradtrack_mobile/core/config/app_config.dart';
import 'package:gradtrack_mobile/core/network/api_client.dart';
import 'package:gradtrack_mobile/core/storage/preferences_storage.dart';
import 'package:gradtrack_mobile/core/storage/token_storage.dart';
import 'package:gradtrack_mobile/state/session_controller.dart';
import 'package:gradtrack_mobile/state/workspace_controller.dart';
import 'package:gradtrack_mobile/ui/screens/auth_screen.dart';
import 'package:gradtrack_mobile/ui/screens/main_shell_screen.dart';
import 'package:gradtrack_mobile/ui/screens/team_setup_screen.dart';
import 'package:gradtrack_mobile/ui/screens/unsupported_role_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _AccountSpec {
  const _AccountSpec({
    required this.token,
    required this.id,
    required this.email,
    required this.displayName,
    required this.systemRole,
    required this.teams,
    required this.reminders,
    required this.focusSessions,
  });

  final String token;
  final String id;
  final String email;
  final String displayName;
  final String systemRole;
  final List<Map<String, dynamic>> teams;
  final List<Map<String, dynamic>> reminders;
  final List<Map<String, dynamic>> focusSessions;
}

class _TeamSpec {
  const _TeamSpec({
    required this.id,
    required this.name,
    required this.milestoneId,
    required this.milestoneName,
    required this.taskId,
    required this.taskTitle,
    required this.feedback,
    required this.versionId,
  });

  final String id;
  final String name;
  final String milestoneId;
  final String milestoneName;
  final String taskId;
  final String taskTitle;
  final String feedback;
  final String versionId;
}

class _ControllableBackend {
  final Map<String, _AccountSpec> accountsByEmail = {};
  final Map<String, _AccountSpec> accountsByToken = {};
  final Map<String, _TeamSpec> teamsByCompositeKey = {};
  final Map<String, int> progressRequestsByTeam = {};

  Completer<void>? team1ProgressGate;
  Completer<void>? team1SubmissionsGate;
  Completer<void>? team1SubmissionsEntered;
  Completer<void>? team2ProgressGate;
  Completer<void>? focusListGate;
  Completer<void>? aliceLoginGate;
  Completer<void>? aliceLoginEntered;

  void registerAccount(_AccountSpec spec) {
    accountsByEmail[spec.email] = spec;
    accountsByToken[spec.token] = spec;
  }

  void registerTeamData(String userId, _TeamSpec spec) {
    teamsByCompositeKey['$userId::${spec.id}'] = spec;
  }

  http.Client createClient() {
    return MockClient((request) async {
      final path = request.url.path;

      if (path == '/auth/login') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final email = body['email'] as String;
        if (email == 'alice@university.edu' && aliceLoginGate != null) {
          if (aliceLoginEntered != null && !aliceLoginEntered!.isCompleted) {
            aliceLoginEntered!.complete();
          }
          await aliceLoginGate!.future;
        }
        final account = accountsByEmail[email];
        if (account == null) {
          return http.Response('{"detail":"Invalid credentials"}', 401);
        }
        return http.Response(
          jsonEncode({
            'access_token': account.token,
            'token_type': 'Bearer',
            'expires_in': 900,
          }),
          200,
        );
      }

      final authHeader = request.headers['Authorization'] ?? '';
      final token = authHeader.startsWith('Bearer ')
          ? authHeader.substring('Bearer '.length)
          : '';
      final account = accountsByToken[token];
      if (account == null) {
        return http.Response('{"detail":"Unauthorized"}', 401);
      }

      if (path == '/auth/me') {
        return http.Response(
          jsonEncode({
            'id': account.id,
            'email': account.email,
            'display_name': account.displayName,
            'system_role': account.systemRole,
            'has_avatar': false,
          }),
          200,
        );
      }

      if (path == '/teams') {
        return http.Response(jsonEncode(account.teams), 200);
      }

      if (path == '/notifications') {
        return http.Response(jsonEncode(account.reminders), 200);
      }

      if (path == '/focus-sessions' && request.method == 'GET') {
        if (focusListGate != null && !focusListGate!.isCompleted) {
          await focusListGate!.future;
        }
        return http.Response(jsonEncode(account.focusSessions), 200);
      }

      final progressMatch = RegExp(r'^/teams/([^/]+)/progress$')
          .firstMatch(path);
      if (progressMatch != null) {
        final teamId = progressMatch.group(1)!;
        progressRequestsByTeam[teamId] =
            (progressRequestsByTeam[teamId] ?? 0) + 1;
        if (teamId == 'team-1' &&
            team1ProgressGate != null &&
            !team1ProgressGate!.isCompleted) {
          await team1ProgressGate!.future;
        }
        if (teamId == 'team-2' &&
            team2ProgressGate != null &&
            !team2ProgressGate!.isCompleted) {
          await team2ProgressGate!.future;
        }
        final spec = teamsByCompositeKey['${account.id}::$teamId'];
        if (spec == null) {
          return http.Response('{"detail":"Team not found"}', 404);
        }
        return http.Response(
          jsonEncode({
            'team_id': spec.id,
            'team_name': spec.name,
            'as_of': '2026-12-08T10:00:00Z',
            'tasks': {
              'total': 1,
              'todo': 1,
              'in_progress': 0,
              'done': 0,
              'overdue': 0,
            },
            'tasks_by_assignee': const [],
            'milestones': {
              'total': 1,
              'scheduled': 1,
              'due_soon': 0,
              'overdue': 0,
              'not_submitted': 0,
              'pending_review': 0,
              'returned': 1,
              'approved': 0,
            },
            'late_submissions': 0,
            'upcoming': const [],
          }),
          200,
        );
      }

      final milestonesMatch = RegExp(r'^/teams/([^/]+)/milestones$')
          .firstMatch(path);
      if (milestonesMatch != null) {
        final teamId = milestonesMatch.group(1)!;
        final spec = teamsByCompositeKey['${account.id}::$teamId'];
        if (spec == null) {
          return http.Response('{"detail":"Team not found"}', 404);
        }
        return http.Response(
          jsonEncode([
            {
              'id': spec.milestoneId,
              'team_id': spec.id,
              'name': spec.milestoneName,
              'description': 'Milestone for ${spec.name}',
              'due_at': '2026-12-20T23:59:00Z',
              'deadline_status': 'scheduled',
              'created_at': '2026-11-01T10:00:00Z',
              'updated_at': '2026-11-01T10:00:00Z',
            },
          ]),
          200,
        );
      }

      final submissionsMatch = RegExp(
        r'^/teams/([^/]+)/milestones/([^/]+)/submissions$',
      ).firstMatch(path);
      if (submissionsMatch != null) {
        final teamId = submissionsMatch.group(1)!;
        final milestoneId = submissionsMatch.group(2)!;
        if (teamId == 'team-1' &&
            team1SubmissionsGate != null &&
            !team1SubmissionsGate!.isCompleted) {
          if (team1SubmissionsEntered != null &&
              !team1SubmissionsEntered!.isCompleted) {
            team1SubmissionsEntered!.complete();
          }
          await team1SubmissionsGate!.future;
        }
        final spec = teamsByCompositeKey['${account.id}::$teamId'];
        if (spec == null || spec.milestoneId != milestoneId) {
          return http.Response('[]', 200);
        }
        return http.Response(
          jsonEncode([
            {
              'id': spec.versionId,
              'submission_id': 'sub-${spec.milestoneId}',
              'milestone_id': spec.milestoneId,
              'team_id': spec.id,
              'version_number': 1,
              'submitted_by': account.id,
              'submitted_at': '2026-12-03T12:00:00Z',
              'deadline_at_submission': '2026-12-20T23:59:00Z',
              'is_late': false,
              'source_type': 'link',
              'original_filename': null,
              'file_size_bytes': null,
              'media_type': null,
              'url': 'https://example.org/${spec.id}',
              'review_status': 'returned',
            },
          ]),
          200,
        );
      }

      final reviewMatch = RegExp(
        r'^/teams/([^/]+)/milestones/([^/]+)/submissions/([^/]+)/review$',
      ).firstMatch(path);
      if (reviewMatch != null) {
        final teamId = reviewMatch.group(1)!;
        final versionId = reviewMatch.group(3)!;
        final spec = teamsByCompositeKey['${account.id}::$teamId'];
        if (spec == null || spec.versionId != versionId) {
          return http.Response('{"detail":"Not found"}', 404);
        }
        return http.Response(
          jsonEncode({
            'id': 'rev-${spec.id}',
            'version_id': spec.versionId,
            'reviewer_id': 'u-sup',
            'decision': 'returned',
            'feedback': spec.feedback,
            'reviewed_at': '2026-12-04T15:00:00Z',
          }),
          200,
        );
      }

      final tasksMatch = RegExp(r'^/teams/([^/]+)/tasks$').firstMatch(path);
      if (tasksMatch != null) {
        final teamId = tasksMatch.group(1)!;
        final spec = teamsByCompositeKey['${account.id}::$teamId'];
        if (spec == null) return http.Response('[]', 200);
        return http.Response(
          jsonEncode([
            {
              'id': spec.taskId,
              'team_id': spec.id,
              'title': spec.taskTitle,
              'description': null,
              'status': 'todo',
              'priority': 'medium',
              'created_by': account.id,
              'assignee_id': account.id,
              'updated_by': account.id,
              'completed_by': null,
              'due_at': '2026-12-10T23:59:00Z',
              'estimated_minutes': 45,
              'milestone_id': spec.milestoneId,
              'parent_task_id': null,
              'completed_at': null,
              'created_at': '2026-12-01T10:00:00Z',
              'updated_at': '2026-12-01T10:00:00Z',
            },
          ]),
          200,
        );
      }

      final calendarMatch = RegExp(r'^/teams/([^/]+)/calendar$')
          .firstMatch(path);
      if (calendarMatch != null) {
        final teamId = calendarMatch.group(1)!;
        final spec = teamsByCompositeKey['${account.id}::$teamId'];
        if (spec == null) return http.Response('[]', 200);
        return http.Response(
          jsonEncode([
            {
              'kind': 'milestone',
              'id': spec.milestoneId,
              'team_id': spec.id,
              'title': '${spec.name} calendar event',
              'due_at': '2026-12-20T23:59:00Z',
              'deadline_status': 'scheduled',
              'review_status': 'returned',
            },
          ]),
          200,
        );
      }

      return http.Response('{"detail":"Not found"}', 404);
    });
  }
}

Map<String, dynamic> _teamJson({
  required String id,
  required String name,
  required String userId,
  required String displayName,
}) {
  return {
    'id': id,
    'name': name,
    'created_at': '2026-10-01T10:00:00Z',
    'supervisor_id': 'u-sup',
    'members': [
      {
        'user_id': userId,
        'display_name': displayName,
        'role': 'leader',
        'has_avatar': false,
      },
    ],
  };
}

Map<String, dynamic> _reminderJson({
  required String id,
  required String title,
  required String teamId,
}) {
  return {
    'id': id,
    'kind': 'milestone_due_soon',
    'source_id': 'ms-$id',
    'team_id': teamId,
    'title': title,
    'due_at': '2026-12-20T23:59:00Z',
    'is_read': false,
    'read_at': null,
  };
}

Map<String, dynamic> _focusJson({
  required String id,
  required String userId,
  String? taskId,
}) {
  return {
    'id': id,
    'user_id': userId,
    'task_id': taskId,
    'state': 'running',
    'started_at': '2026-12-08T10:00:00Z',
    'paused_at': null,
    'finished_at': null,
    'active_duration_microseconds': 120000000,
    'active_duration_seconds': 120.0,
    'created_at': '2026-12-08T10:00:00Z',
    'updated_at': '2026-12-08T10:02:00Z',
  };
}

SessionController _buildTestSession(
  _ControllableBackend backend, {
  TokenStorage? tokenStorage,
}) {
  final storage = tokenStorage ?? MemoryTokenStorage();
  late SessionController session;
  final client = ApiClient(
    baseUrl: 'http://127.0.0.1:8000',
    httpClient: backend.createClient(),
    tokenProvider: () {
      // SessionController writes the token to tokenStorage right after login;
      // synchronous access is needed, so mirror via a simple field below.
      return _SyncTokenBridge.tokens[storage];
    },
    onUnauthorized: () => session.handleUnauthorized(),
  );
  session = SessionController(
    initialConfig: const AppConfig(apiBaseUrl: 'http://127.0.0.1:8000'),
    tokenStorage: _BridgedTokenStorage(storage),
    preferencesStorage: MemoryPreferencesStorage(onboardingCompleted: true),
    apiClient: client,
  );
  return session;
}

class _SyncTokenBridge {
  static final Map<TokenStorage, String?> tokens = {};
}

class _BridgedTokenStorage implements TokenStorage {
  _BridgedTokenStorage(this._inner);
  final TokenStorage _inner;

  @override
  Future<void> clearToken() async {
    _SyncTokenBridge.tokens[_inner] = null;
    await _inner.clearToken();
  }

  @override
  Future<String?> readToken() async {
    final val = await _inner.readToken();
    _SyncTokenBridge.tokens[_inner] = val;
    return val;
  }

  @override
  Future<void> writeToken(String token) async {
    _SyncTokenBridge.tokens[_inner] = token;
    await _inner.writeToken(token);
  }

  @override
  Future<String?> readTokenApiBaseUrl() => _inner.readTokenApiBaseUrl();

  @override
  Future<void> writeTokenApiBaseUrl(String? apiBaseUrl) =>
      _inner.writeTokenApiBaseUrl(apiBaseUrl);
}

_ControllableBackend _seedStandardBackend() {
  final backend = _ControllableBackend();

  backend.registerAccount(
    _AccountSpec(
      token: 'tok-alice',
      id: 'u-alice',
      email: 'alice@university.edu',
      displayName: 'Alice One',
      systemRole: 'student',
      teams: [
        _teamJson(
          id: 'team-1',
          name: 'Team Alpha',
          userId: 'u-alice',
          displayName: 'Alice One',
        ),
        _teamJson(
          id: 'team-2',
          name: 'Team Gamma',
          userId: 'u-alice',
          displayName: 'Alice One',
        ),
      ],
      reminders: [
        _reminderJson(
          id: 'rem-alice',
          title: 'Alice personal reminder',
          teamId: 'team-1',
        ),
      ],
      focusSessions: [
        _focusJson(
          id: 'focus-alice',
          userId: 'u-alice',
          taskId: 'task-alice-1',
        ),
      ],
    ),
  );
  backend.registerTeamData(
    'u-alice',
    const _TeamSpec(
      id: 'team-1',
      name: 'Team Alpha',
      milestoneId: 'ms-alpha-1',
      milestoneName: 'Alpha Proposal',
      taskId: 'task-alice-1',
      taskTitle: 'Alice Alpha Task',
      feedback: 'Alpha feedback',
      versionId: 'ver-alpha-1',
    ),
  );
  backend.registerTeamData(
    'u-alice',
    const _TeamSpec(
      id: 'team-2',
      name: 'Team Gamma',
      milestoneId: 'ms-gamma-1',
      milestoneName: 'Gamma Architecture',
      taskId: 'task-alice-2',
      taskTitle: 'Alice Gamma Task',
      feedback: 'Gamma feedback',
      versionId: 'ver-gamma-1',
    ),
  );

  // Account B (Bob) ALSO has teamId == 'team-1' (collision test!)
  backend.registerAccount(
    _AccountSpec(
      token: 'tok-bob',
      id: 'u-bob',
      email: 'bob@university.edu',
      displayName: 'Bob Two',
      systemRole: 'student',
      teams: [
        _teamJson(
          id: 'team-1',
          name: 'Team Beta',
          userId: 'u-bob',
          displayName: 'Bob Two',
        ),
      ],
      reminders: [
        _reminderJson(
          id: 'rem-bob',
          title: 'Bob personal reminder',
          teamId: 'team-1',
        ),
      ],
      focusSessions: [
        _focusJson(id: 'focus-bob', userId: 'u-bob', taskId: 'task-bob-1'),
      ],
    ),
  );
  backend.registerTeamData(
    'u-bob',
    const _TeamSpec(
      id: 'team-1',
      name: 'Team Beta',
      milestoneId: 'ms-beta-1',
      milestoneName: 'Beta Prototype',
      taskId: 'task-bob-1',
      taskTitle: 'Bob Beta Task',
      feedback: 'Beta feedback',
      versionId: 'ver-beta-1',
    ),
  );

  backend.registerAccount(
    const _AccountSpec(
      token: 'tok-sup',
      id: 'u-sup',
      email: 'supervisor@university.edu',
      displayName: 'Dr. Tariq Hassan',
      systemRole: 'supervisor',
      teams: [],
      reminders: [],
      focusSessions: [],
    ),
  );

  backend.registerAccount(
    const _AccountSpec(
      token: 'tok-coord',
      id: 'u-coord',
      email: 'coordinator@university.edu',
      displayName: 'Dr. Mona Sami',
      systemRole: 'coordinator',
      teams: [],
      reminders: [],
      focusSessions: [],
    ),
  );

  return backend;
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('Mobile state isolation and race protection', () {
    test(
      'sign-out during a pending sign-in cannot restore the previous account',
      () async {
        final backend = _seedStandardBackend();
        final storage = MemoryTokenStorage();
        final session = _buildTestSession(backend, tokenStorage: storage);
        final workspace = WorkspaceController(session);
        addTearDown(() {
          workspace.dispose();
          session.dispose();
        });

        await session.signIn(
          email: 'bob@university.edu',
          password: 'valid_long_passphrase_2026',
        );
        await workspace.ensureLoaded();
        expect(workspace.progress?.teamName, 'Team Beta');

        backend.aliceLoginGate = Completer<void>();
        backend.aliceLoginEntered = Completer<void>();
        final pendingSignIn = session.signIn(
          email: 'alice@university.edu',
          password: 'valid_long_passphrase_2026',
        );
        await backend.aliceLoginEntered!.future;
        await session.signOut();
        expect(workspace.progress, isNull);
        expect(workspace.tasks, isEmpty);
        expect(workspace.reminders, isEmpty);
        expect(workspace.focusSessions, isEmpty);

        backend.aliceLoginGate!.complete();
        await pendingSignIn;

        expect(session.isAuthenticated, isFalse);
        expect(session.currentUser, isNull);
        expect(session.phase, SessionPhase.unauthenticated);
        expect(await storage.readToken(), isNull);
      },
    );

    test('sign-out clears all workspace state and another account with same team ID does not reuse cache', () async {
      final backend = _seedStandardBackend();
      final session = _buildTestSession(backend);
      final workspace = WorkspaceController(session);
      addTearDown(() {
        workspace.dispose();
        session.dispose();
      });

      await session.signIn(
        email: 'alice@university.edu',
        password: 'valid_long_passphrase_2026',
      );
      await workspace.ensureLoaded();

      expect(workspace.progress?.teamName, 'Team Alpha');
      expect(workspace.milestones.single.id, 'ms-alpha-1');
      expect(workspace.tasks.single.title, 'Alice Alpha Task');
      expect(workspace.reminders.single.title, 'Alice personal reminder');
      expect(workspace.focusSessions.single.id, 'focus-alice');
      expect(
        workspace.latestReviewsByMilestone['ms-alpha-1']?.feedback,
        'Alpha feedback',
      );
      expect(backend.progressRequestsByTeam['team-1'], 1);

      // Sign out -> all workspace fields must be wiped immediately.
      await session.signOut();
      expect(workspace.progress, isNull);
      expect(workspace.milestones, isEmpty);
      expect(workspace.submissionsByMilestone, isEmpty);
      expect(workspace.latestReviewsByMilestone, isEmpty);
      expect(workspace.tasks, isEmpty);
      expect(workspace.calendarItems, isEmpty);
      expect(workspace.reminders, isEmpty);
      expect(workspace.focusSessions, isEmpty);

      // Sign in as Bob who also has team-1 -> must NOT reuse Alice's cache.
      await session.signIn(
        email: 'bob@university.edu',
        password: 'valid_long_passphrase_2026',
      );
      await workspace.ensureLoaded();

      expect(backend.progressRequestsByTeam['team-1'], 2);
      expect(workspace.progress?.teamName, 'Team Beta');
      expect(workspace.milestones.single.id, 'ms-beta-1');
      expect(workspace.tasks.single.title, 'Bob Beta Task');
      expect(workspace.reminders.single.title, 'Bob personal reminder');
      expect(workspace.focusSessions.single.id, 'focus-bob');
      expect(
        workspace.latestReviewsByMilestone['ms-beta-1']?.feedback,
        'Beta feedback',
      );
      expect(workspace.latestReviewsByMilestone['ms-alpha-1'], isNull);
    });

    test('direct account change without signOut clears prior state and ignores stale in-flight responses', () async {
      final backend = _seedStandardBackend();
      final session = _buildTestSession(backend);
      final workspace = WorkspaceController(session);
      addTearDown(() {
        workspace.dispose();
        session.dispose();
      });

      await session.signIn(
        email: 'alice@university.edu',
        password: 'valid_long_passphrase_2026',
      );
      await workspace.ensureLoaded();
      expect(workspace.focusSessions.single.id, 'focus-alice');

      // Start a delayed focus refresh for Alice, then switch directly to Bob.
      backend.focusListGate = Completer<void>();
      final aliceFocusFuture = workspace.refreshFocusSessions();

      await session.signIn(
        email: 'bob@university.edu',
        password: 'valid_long_passphrase_2026',
      );

      // Prior Alice state must already be cleared before Bob loads.
      expect(workspace.progress, isNull);
      expect(workspace.tasks, isEmpty);
      expect(workspace.reminders, isEmpty);
      expect(workspace.focusSessions, isEmpty);

      // Complete the stale Alice focus request before Bob loads -> must be ignored.
      backend.focusListGate!.complete();
      await aliceFocusFuture;
      expect(workspace.focusSessions, isEmpty);

      await workspace.ensureLoaded();
      expect(workspace.progress?.teamName, 'Team Beta');
      expect(workspace.focusSessions.single.id, 'focus-bob');
      expect(workspace.reminders.single.id, 'rem-bob');
    });

    test('session expiry clears workspace state and overlapping team requests resolving in reverse order do not overwrite newer team', () async {
      final backend = _seedStandardBackend();
      final session = _buildTestSession(backend);
      final workspace = WorkspaceController(session);
      addTearDown(() {
        workspace.dispose();
        session.dispose();
      });

      await session.signIn(
        email: 'alice@university.edu',
        password: 'valid_long_passphrase_2026',
      );
      await workspace.ensureLoaded();
      expect(workspace.progress?.teamName, 'Team Alpha');
      expect(workspace.reminders.single.id, 'rem-alice');
      expect(workspace.focusSessions.single.id, 'focus-alice');

      // Hold team-1 refresh, then switch to team-2 and hold team-2 refresh.
      backend.team1ProgressGate = Completer<void>();
      final team1Future = workspace.refreshAll();

      session.selectTeam('team-2');
      // Team-scoped fields clear immediately while user-scoped reminders & focus remain.
      expect(workspace.progress, isNull);
      expect(workspace.milestones, isEmpty);
      expect(workspace.tasks, isEmpty);
      expect(workspace.submissionsByMilestone, isEmpty);
      expect(workspace.latestReviewsByMilestone, isEmpty);
      expect(workspace.calendarItems, isEmpty);
      expect(workspace.reminders.single.id, 'rem-alice');
      expect(workspace.focusSessions.single.id, 'focus-alice');

      backend.team2ProgressGate = Completer<void>();
      final team2Future = workspace.ensureLoaded();

      // Resolve team-2 FIRST, then resolve older team-1 AFTER.
      backend.team2ProgressGate!.complete();
      await team2Future;
      expect(workspace.progress?.teamName, 'Team Gamma');
      expect(workspace.tasks.single.title, 'Alice Gamma Task');

      backend.team1ProgressGate!.complete();
      await team1Future;

      // Visible state must remain Team Gamma, never reverted to Team Alpha.
      expect(workspace.progress?.teamName, 'Team Gamma');
      expect(workspace.milestones.single.id, 'ms-gamma-1');
      expect(workspace.tasks.single.title, 'Alice Gamma Task');
      expect(
        workspace.latestReviewsByMilestone['ms-gamma-1']?.feedback,
        'Gamma feedback',
      );
      expect(
        workspace.submissionsByMilestone.containsKey('ms-alpha-1'),
        isFalse,
      );

      // Session expiry (401) must clear both team and personal data.
      await session.handleUnauthorized();
      expect(workspace.progress, isNull);
      expect(workspace.milestones, isEmpty);
      expect(workspace.tasks, isEmpty);
      expect(workspace.reminders, isEmpty);
      expect(workspace.focusSessions, isEmpty);
    });

    test('stale milestone refresh and nested milestone detail fetches after team switch do not mutate new team state', () async {
      final backend = _seedStandardBackend();
      final session = _buildTestSession(backend);
      final workspace = WorkspaceController(session);
      addTearDown(() {
        workspace.dispose();
        session.dispose();
      });

      await session.signIn(
        email: 'alice@university.edu',
        password: 'valid_long_passphrase_2026',
      );
      await workspace.ensureLoaded();

      // 1. Stale refreshMilestone after switching teams.
      backend.team1SubmissionsGate = Completer<void>();
      final staleMilestoneFuture = workspace.refreshMilestone('ms-alpha-1');

      session.selectTeam('team-2');
      await workspace.ensureLoaded();
      expect(workspace.progress?.teamName, 'Team Gamma');
      expect(workspace.submissionsByMilestone.keys, ['ms-gamma-1']);

      backend.team1SubmissionsGate!.complete();
      await staleMilestoneFuture;

      expect(workspace.progress?.teamName, 'Team Gamma');
      expect(workspace.submissionsByMilestone.keys, ['ms-gamma-1']);
      expect(
        workspace.latestReviewsByMilestone['ms-gamma-1']?.feedback,
        'Gamma feedback',
      );
      expect(
        workspace.latestReviewsByMilestone.containsKey('ms-alpha-1'),
        isFalse,
      );

      // 2. Stale nested _loadMilestoneDetails inside refreshAll after switching teams.
      session.selectTeam('team-1');
      backend.team1SubmissionsEntered = Completer<void>();
      backend.team1SubmissionsGate = Completer<void>();
      final team1RefreshFuture = workspace.refreshAll();
      await backend.team1SubmissionsEntered!.future;

      session.selectTeam('team-2');
      await workspace.ensureLoaded();
      expect(workspace.progress?.teamName, 'Team Gamma');

      backend.team1SubmissionsGate!.complete();
      await team1RefreshFuture;

      expect(workspace.progress?.teamName, 'Team Gamma');
      expect(workspace.submissionsByMilestone.keys, ['ms-gamma-1']);
      expect(
        workspace.submissionsByMilestone.containsKey('ms-alpha-1'),
        isFalse,
      );
    });
  });

  group('Authenticated navigation cleanup', () {
    testWidgets(
      'session expiry returns to authentication instead of leaving a pushed screen visible',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final backend = _seedStandardBackend();
        final session = _buildTestSession(backend);
        final workspace = WorkspaceController(session);
        addTearDown(() {
          workspace.dispose();
          session.dispose();
        });

        await session.signIn(
          email: 'alice@university.edu',
          password: 'valid_long_passphrase_2026',
        );
        await workspace.ensureLoaded();

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(412, 915),
              disableAnimations: true,
            ),
            child: GradTrackApp(
              sessionController: session,
              workspaceController: workspace,
              autoBootstrap: false,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(MainShellScreen), findsOneWidget);

        await tester.tap(find.byIcon(Icons.grid_view_outlined));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('more_tile_focus')));
        await tester.pumpAndSettle();
        expect(find.text('Focus session'), findsOneWidget);

        await session.handleUnauthorized();
        await tester.pumpAndSettle();

        expect(session.phase, SessionPhase.unauthenticated);
        expect(find.byType(AuthScreen), findsOneWidget);
        expect(find.text('Focus session'), findsNothing);
      },
    );
  });

  group('Non-student mobile route guard', () {
    testWidgets(
      'Supervisor login opens the team invitation flow with working sign-out',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final backend = _seedStandardBackend();
        final session = _buildTestSession(backend);
        await session.completeOnboarding();
        final workspace = WorkspaceController(session);
        addTearDown(() {
          workspace.dispose();
          session.dispose();
        });

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(412, 915),
              disableAnimations: true,
            ),
            child: GradTrackApp(
              sessionController: session,
              workspaceController: workspace,
              autoBootstrap: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('welcome_sign_in_button')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('auth_email_field')),
          'supervisor@university.edu',
        );
        await tester.enterText(
          find.byKey(const Key('auth_password_field')),
          'valid_long_passphrase_2026',
        );
        await tester.ensureVisible(find.byKey(const Key('auth_submit_button')));
        await tester.tap(find.byKey(const Key('auth_submit_button')));
        await tester.pumpAndSettle();

        expect(session.phase, SessionPhase.needsTeam);
        expect(find.byType(TeamSetupScreen), findsOneWidget);
        expect(find.byType(MainShellScreen), findsNothing);
        expect(find.text('Join an assigned team'), findsOneWidget);
        expect(
          find.byKey(const Key('team_invitation_code_field')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<TextField>(
                find.byKey(const Key('team_invitation_code_field')),
              )
              .textCapitalization,
          TextCapitalization.none,
        );
        expect(find.text('Create a team'), findsNothing);
        expect(find.text('Join as Supervisor'), findsOneWidget);

        await tester.tap(find.text('Sign out'));
        await tester.pumpAndSettle();

        expect(session.isAuthenticated, isFalse);
        expect(session.phase, SessionPhase.unauthenticated);
        expect(find.byType(AuthScreen), findsOneWidget);
        expect(find.byType(UnsupportedRoleScreen), findsNothing);
      },
    );

    testWidgets(
      'Legacy Coordinator bootstrap stays outside both supported workspaces',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final backend = _seedStandardBackend();
        final tokenStorage = MemoryTokenStorage();
        await tokenStorage.writeToken('tok-coord');
        await tokenStorage.writeTokenApiBaseUrl('http://127.0.0.1:8000');
        final session = _buildTestSession(backend, tokenStorage: tokenStorage);
        final workspace = WorkspaceController(session);
        addTearDown(() {
          workspace.dispose();
          session.dispose();
        });

        await session.bootstrap();

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(412, 915),
              disableAnimations: true,
            ),
            child: GradTrackApp(
              sessionController: session,
              workspaceController: workspace,
              autoBootstrap: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(session.phase, SessionPhase.unsupportedRole);
        expect(find.byType(UnsupportedRoleScreen), findsOneWidget);
        expect(find.byType(MainShellScreen), findsNothing);
        expect(find.text('Unsupported account'), findsOneWidget);
        expect(find.textContaining('Coordinator'), findsNothing);
        expect(find.text('Dr. Mona Sami'), findsOneWidget);
      },
    );
  });
}
