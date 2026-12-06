import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gradtrack_mobile/app.dart';
import 'package:gradtrack_mobile/core/config/app_config.dart';
import 'package:gradtrack_mobile/core/network/api_client.dart';
import 'package:gradtrack_mobile/core/storage/preferences_storage.dart';
import 'package:gradtrack_mobile/core/storage/token_storage.dart';
import 'package:gradtrack_mobile/core/theme/gt_theme.dart';
import 'package:gradtrack_mobile/state/session_controller.dart';
import 'package:gradtrack_mobile/state/workspace_controller.dart';
import 'package:gradtrack_mobile/ui/screens/focus_screen.dart';
import 'package:gradtrack_mobile/ui/screens/milestone_detail_screen.dart';
import 'package:gradtrack_mobile/ui/widgets/gt_animations.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _FakeBackend {
  final List<String> statusPatchPayloads = <String>[];
  final List<String> focusActions = <String>[];
  String task1Status = 'todo';
  String task2Status = 'in_progress';
  bool hasV2Submission = false;
  final List<Map<String, dynamic>> focusSessions = <Map<String, dynamic>>[];
  int _focusCounter = 0;

  http.Client createClient() {
    return MockClient((request) async {
      final path = request.url.path;

      if (path == '/health') {
        return http.Response('{"status":"ok"}', 200);
      }
      if (path == '/auth/login') {
        return http.Response(
          jsonEncode({
            'access_token': 'jwt_test_token',
            'token_type': 'Bearer',
            'expires_in': 900,
          }),
          200,
        );
      }
      if (path == '/auth/me') {
        return http.Response(
          jsonEncode({
            'id': 'u-mariam',
            'email': 'mariam.adel@university.edu',
            'display_name': 'Mariam Adel',
            'system_role': 'student',
            'has_avatar': false,
          }),
          200,
        );
      }
      if (path == '/teams') {
        return http.Response(
          jsonEncode([
            {
              'id': 'team-1',
              'name': 'Team Helios',
              'created_at': '2026-10-01T10:00:00Z',
              'supervisor_id': 'u-sup',
              'members': [
                {
                  'user_id': 'u-mariam',
                  'display_name': 'Mariam Adel',
                  'role': 'member',
                  'has_avatar': false,
                },
                {
                  'user_id': 'u-nour',
                  'display_name': 'Nour El-Sayed',
                  'role': 'leader',
                  'has_avatar': false,
                },
              ],
            },
          ]),
          200,
        );
      }
      if (path == '/teams/team-1/progress') {
        final doneCount =
            (task1Status == 'done' ? 1 : 0) + (task2Status == 'done' ? 1 : 0);
        return http.Response(
          jsonEncode({
            'team_id': 'team-1',
            'team_name': 'Team Helios',
            'as_of': '2026-12-08T10:00:00Z',
            'tasks': {
              'total': 2,
              'todo': task1Status == 'todo' ? 1 : 0,
              'in_progress': task2Status == 'in_progress' ? 1 : 0,
              'done': doneCount,
              'overdue': 0,
            },
            'tasks_by_assignee': const [],
            'milestones': {
              'total': 2,
              'scheduled': 1,
              'due_soon': 1,
              'overdue': 0,
              'not_submitted': 0,
              'pending_review': hasV2Submission ? 1 : 0,
              'returned': hasV2Submission ? 0 : 1,
              'approved': 1,
            },
            'late_submissions': 0,
            'upcoming': const [],
          }),
          200,
        );
      }
      if (path == '/teams/team-1/milestones') {
        return http.Response(
          jsonEncode([
            {
              'id': 'ms-1',
              'team_id': 'team-1',
              'name': 'System design document',
              'description': 'Architecture and ERD.',
              'due_at': '2026-12-06T23:59:00Z',
              'deadline_status': 'overdue',
              'created_at': '2026-11-01T10:00:00Z',
              'updated_at': '2026-11-01T10:00:00Z',
            },
            {
              'id': 'ms-2',
              'team_id': 'team-1',
              'name': 'UI wireframes',
              'description': 'Mobile and web flows.',
              'due_at': '2026-12-20T23:59:00Z',
              'deadline_status': 'due_soon',
              'created_at': '2026-11-01T10:00:00Z',
              'updated_at': '2026-11-01T10:00:00Z',
            },
          ]),
          200,
        );
      }
      if (path == '/teams/team-1/milestones/ms-1/submissions') {
        return http.Response(
          jsonEncode([
            {
              'id': 'ver-ms1-1',
              'submission_id': 'sub-ms1',
              'milestone_id': 'ms-1',
              'team_id': 'team-1',
              'version_number': 1,
              'submitted_by': 'u-nour',
              'submitted_at': '2026-12-06T12:00:00Z',
              'deadline_at_submission': '2026-12-06T23:59:00Z',
              'is_late': false,
              'source_type': 'link',
              'original_filename': null,
              'file_size_bytes': null,
              'media_type': null,
              'url': 'https://example.org/sdd-v1',
              'review_status': 'approved',
            },
          ]),
          200,
        );
      }
      if (path ==
          '/teams/team-1/milestones/ms-1/submissions/ver-ms1-1/review') {
        return http.Response(
          jsonEncode({
            'id': 'rev-1',
            'version_id': 'ver-ms1-1',
            'reviewer_id': 'u-sup',
            'decision': 'approved',
            'feedback': 'Well structured architecture.',
            'reviewed_at': '2026-12-07T09:00:00Z',
          }),
          200,
        );
      }
      if (path == '/teams/team-1/milestones/ms-2/submissions') {
        final list = [
          {
            'id': 'ver-ms2-1',
            'submission_id': 'sub-ms2',
            'milestone_id': 'ms-2',
            'team_id': 'team-1',
            'version_number': 1,
            'submitted_by': 'u-mariam',
            'submitted_at': '2026-12-03T12:00:00Z',
            'deadline_at_submission': '2026-12-20T23:59:00Z',
            'is_late': false,
            'source_type': 'link',
            'original_filename': null,
            'file_size_bytes': null,
            'media_type': null,
            'url': 'https://example.org/wireframes-v1',
            'review_status': 'returned',
          },
          if (hasV2Submission)
            {
              'id': 'ver-ms2-2',
              'submission_id': 'sub-ms2',
              'milestone_id': 'ms-2',
              'team_id': 'team-1',
              'version_number': 2,
              'submitted_by': 'u-mariam',
              'submitted_at': '2026-12-08T11:42:00Z',
              'deadline_at_submission': '2026-12-20T23:59:00Z',
              'is_late': false,
              'source_type': 'link',
              'original_filename': null,
              'file_size_bytes': null,
              'media_type': null,
              'url': 'https://example.org/wireframes-v2',
              'review_status': 'pending_review',
            },
        ];
        return http.Response(jsonEncode(list), 200);
      }
      if (path ==
          '/teams/team-1/milestones/ms-2/submissions/ver-ms2-1/review') {
        return http.Response(
          jsonEncode({
            'id': 'rev-2',
            'version_id': 'ver-ms2-1',
            'reviewer_id': 'u-sup',
            'decision': 'returned',
            'feedback': 'Add error states for empty team view.',
            'reviewed_at': '2026-12-04T15:00:00Z',
          }),
          200,
        );
      }
      if (path == '/teams/team-1/milestones/ms-2/submissions/revisions/link') {
        hasV2Submission = true;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'id': 'ver-ms2-2',
            'submission_id': 'sub-ms2',
            'milestone_id': 'ms-2',
            'team_id': 'team-1',
            'version_number': 2,
            'submitted_by': 'u-mariam',
            'submitted_at': '2026-12-08T11:42:00Z',
            'deadline_at_submission': '2026-12-20T23:59:00Z',
            'is_late': false,
            'source_type': 'link',
            'original_filename': null,
            'file_size_bytes': null,
            'media_type': null,
            'url': body['url'],
            'review_status': 'pending_review',
          }),
          201,
        );
      }
      if (path == '/teams/team-1/tasks') {
        return http.Response(
          jsonEncode([
            {
              'id': 'task-1',
              'team_id': 'team-1',
              'title': 'Revise wireframes per supervisor feedback',
              'description': 'Include empty states',
              'status': task1Status,
              'priority': 'high',
              'created_by': 'u-nour',
              'assignee_id': 'u-mariam',
              'updated_by': 'u-mariam',
              'completed_by': task1Status == 'done' ? 'u-mariam' : null,
              'due_at': '2026-12-10T23:59:00Z',
              'estimated_minutes': 90,
              'milestone_id': 'ms-2',
              'parent_task_id': null,
              'completed_at': task1Status == 'done'
                  ? '2026-12-08T12:00:00Z'
                  : null,
              'created_at': '2026-12-01T10:00:00Z',
              'updated_at': '2026-12-08T10:00:00Z',
            },
            {
              'id': 'task-2',
              'team_id': 'team-1',
              'title': 'Draft database migration script',
              'description': null,
              'status': task2Status,
              'priority': 'medium',
              'created_by': 'u-nour',
              'assignee_id': 'u-nour',
              'updated_by': 'u-nour',
              'completed_by': null,
              'due_at': '2026-12-12T17:00:00Z',
              'estimated_minutes': 60,
              'milestone_id': 'ms-1',
              'parent_task_id': null,
              'completed_at': null,
              'created_at': '2026-12-02T10:00:00Z',
              'updated_at': '2026-12-02T10:00:00Z',
            },
          ]),
          200,
        );
      }
      if (path == '/teams/team-1/tasks/task-1/status') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        task1Status = body['status'] as String;
        statusPatchPayloads.add(task1Status);
        return http.Response(
          jsonEncode({
            'id': 'task-1',
            'team_id': 'team-1',
            'title': 'Revise wireframes per supervisor feedback',
            'description': 'Include empty states',
            'status': task1Status,
            'priority': 'high',
            'created_by': 'u-nour',
            'assignee_id': 'u-mariam',
            'updated_by': 'u-mariam',
            'completed_by': task1Status == 'done' ? 'u-mariam' : null,
            'due_at': '2026-12-10T23:59:00Z',
            'estimated_minutes': 90,
            'milestone_id': 'ms-2',
            'parent_task_id': null,
            'completed_at': task1Status == 'done'
                ? '2026-12-08T12:00:00Z'
                : null,
            'created_at': '2026-12-01T10:00:00Z',
            'updated_at': '2026-12-08T12:00:00Z',
          }),
          200,
        );
      }
      if (path == '/teams/team-1/calendar') {
        return http.Response(jsonEncode(const []), 200);
      }
      if (path == '/notifications') {
        return http.Response(
          jsonEncode([
            {
              'id': 'rem-1',
              'kind': 'milestone_due_soon',
              'source_id': 'ms-2',
              'team_id': 'team-1',
              'title': 'UI wireframes',
              'due_at': '2026-12-20T23:59:00Z',
              'is_read': false,
              'read_at': null,
            },
          ]),
          200,
        );
      }
      if (path == '/focus-sessions' && request.method == 'GET') {
        return http.Response(jsonEncode(focusSessions), 200);
      }
      if (path == '/focus-sessions' && request.method == 'POST') {
        _focusCounter++;
        String? taskId;
        if (request.body.trim().isNotEmpty) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (body.containsKey('task_id')) {
            taskId = body['task_id'] as String?;
          }
        }
        final created = _makeFocusPayload(
          id: 'focus-$_focusCounter',
          taskId: taskId,
          state: 'running',
        );
        focusSessions.insert(0, created);
        focusActions.add('start:${created['id']}:${taskId ?? 'unlinked'}');
        return http.Response(jsonEncode(created), 201);
      }
      final focusMatch = RegExp(
        r'^/focus-sessions/([^/]+)/(pause|resume|finish)$',
      ).firstMatch(path);
      if (focusMatch != null && request.method == 'POST') {
        final sessionId = focusMatch.group(1)!;
        final action = focusMatch.group(2)!;
        final index = focusSessions.indexWhere((s) => s['id'] == sessionId);
        if (index == -1) {
          return http.Response('{"detail":"Focus session not found"}', 404);
        }
        final nextState = switch (action) {
          'pause' => 'paused',
          'resume' => 'running',
          'finish' => 'finished',
          _ => 'running',
        };
        final updated = _makeFocusPayload(
          id: sessionId,
          taskId: focusSessions[index]['task_id'] as String?,
          state: nextState,
        );
        focusSessions[index] = updated;
        focusActions.add('$action:$sessionId');
        return http.Response(jsonEncode(updated), 200);
      }

      return http.Response('{"detail":"Not found"}', 404);
    });
  }

  Map<String, dynamic> _makeFocusPayload({
    required String id,
    required String? taskId,
    required String state,
  }) {
    return {
      'id': id,
      'user_id': 'u-mariam',
      'task_id': taskId,
      'state': state,
      'started_at': '2026-12-08T10:00:00Z',
      'paused_at': state == 'paused' ? '2026-12-08T10:05:00Z' : null,
      'finished_at': state == 'finished' ? '2026-12-08T10:10:00Z' : null,
      'active_duration_microseconds': 300000000,
      'active_duration_seconds': 300.0,
      'created_at': '2026-12-08T10:00:00Z',
      'updated_at': '2026-12-08T10:10:00Z',
    };
  }
}

SessionController _buildSession(
  _FakeBackend backend, {
  bool onboardingCompleted = false,
}) {
  late SessionController session;
  final client = ApiClient(
    baseUrl: 'http://127.0.0.1:8000',
    httpClient: backend.createClient(),
    onUnauthorized: () => session.handleUnauthorized(),
  );
  session = SessionController(
    initialConfig: const AppConfig(apiBaseUrl: 'http://127.0.0.1:8000'),
    tokenStorage: MemoryTokenStorage(),
    preferencesStorage: MemoryPreferencesStorage(
      onboardingCompleted: onboardingCompleted,
    ),
    apiClient: client,
  );
  return session;
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
    'Reduced-motion Splash reveals Continue and routes to Onboarding',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final backend = _FakeBackend();
      final session = _buildSession(backend);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(412, 915),
            disableAnimations: true,
          ),
          child: GradTrackApp(sessionController: session, autoBootstrap: false),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Continue'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('1 OF 3 · PLAN'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('2 OF 3 · COLLABORATE'), findsOneWidget);

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('3 OF 3 · SUBMIT'), findsOneWidget);
      await tester.tap(find.text('Get started'));
      await tester.pumpAndSettle();

      // Completed onboarding routes to canonical Welcome screen first.
      expect(find.text('I already have an account'), findsOneWidget);
      expect(find.textContaining('Google'), findsNothing);
      expect(find.textContaining('OTP'), findsNothing);

      await tester.tap(find.byKey(const Key('welcome_sign_in_button')));
      await tester.pumpAndSettle();

      // Manual auth screen only: no Google or Email OTP.
      expect(find.text('Welcome back to your project.'), findsOneWidget);
      expect(find.textContaining('Google'), findsNothing);
      expect(find.textContaining('OTP'), findsNothing);
    },
  );

  testWidgets(
    'Manual auth validates 16-char password, signs in, completes task & undoes',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final backend = _FakeBackend();
      final session = _buildSession(backend, onboardingCompleted: true);
      await session.completeOnboarding();
      final workspace = WorkspaceController(session);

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
        'mariam.adel@university.edu',
      );
      await tester.enterText(
        find.byKey(const Key('auth_password_field')),
        'short_pw',
      );
      await tester.ensureVisible(find.byKey(const Key('auth_submit_button')));
      await tester.tap(find.byKey(const Key('auth_submit_button')));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Password must be at least 16 characters'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('auth_password_field')),
        'valid_long_passphrase_2026',
      );
      await tester.tap(find.byKey(const Key('auth_submit_button')));
      await tester.pumpAndSettle();

      // Landed on Student Home with Team Helios dashboard data
      expect(find.text('Team Helios'), findsWidgets);
      expect(find.text('UI wireframes'), findsWidgets);

      // Switch to Tasks tab via bottom navigation
      await tester.tap(find.byIcon(Icons.check_box_outlined));
      await tester.pumpAndSettle();

      expect(
        find.text('Revise wireframes per supervisor feedback'),
        findsOneWidget,
      );

      // Complete assigned task -> triggers PATCH done + Undo toast
      await tester.tap(
        find.bySemanticsLabel(
          'Mark done: Revise wireframes per supervisor feedback',
        ),
      );
      await tester.pumpAndSettle();

      expect(backend.statusPatchPayloads, ['done']);
      expect(find.text('Undo'), findsOneWidget);

      // Tap Undo -> reverts back to todo
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(backend.statusPatchPayloads, ['done', 'todo']);

      // Switch to All team tab -> verify non-leader cannot toggle teammate's task
      await tester.tap(find.text('All team'));
      await tester.pumpAndSettle();
      expect(find.text('Draft database migration script'), findsOneWidget);
      final teammateCheckboxFinder = find.byWidgetPredicate(
        (w) =>
            w is GtSparkCheckbox &&
            w.semanticLabel == 'Mark done: Draft database migration script',
      );
      expect(teammateCheckboxFinder, findsOneWidget);
      expect(
        tester.widget<GtSparkCheckbox>(teammateCheckboxFinder).enabled,
        isFalse,
      );
      await tester.tap(teammateCheckboxFinder);
      await tester.pumpAndSettle();
      expect(backend.statusPatchPayloads, ['done', 'todo']);
    },
  );

  testWidgets(
    'Submission flow shows receipt and approved milestone shows seal',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final backend = _FakeBackend();
      final session = _buildSession(backend, onboardingCompleted: true);
      await session.signIn(
        email: 'mariam.adel@university.edu',
        password: 'valid_long_passphrase_2026',
      );
      final workspace = WorkspaceController(session);
      await workspace.ensureLoaded();

      // 1. Returned milestone -> submit v2 link -> SubmissionSentScreen receipt
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(412, 915),
            disableAnimations: true,
          ),
          child: MaterialApp(
            theme: GtTheme.light(),
            home: MilestoneDetailScreen(
              session: session,
              workspace: workspace,
              milestoneId: 'ms-2',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Add error states for empty team view.'),
        findsOneWidget,
      );
      await tester.tap(find.text('HTTPS link'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('submission_link_field')),
        'https://example.org/wireframes-v2',
      );
      await tester.ensureVisible(
        find.byKey(const Key('submission_submit_button')),
      );
      await tester.tap(find.byKey(const Key('submission_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Submission sent'), findsOneWidget);
      expect(find.text('v2'), findsOneWidget);
      expect(find.text('Submitted · awaiting review'), findsOneWidget);

      // 2. Approved milestone -> Milestone Approved seal screen
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(412, 915),
            disableAnimations: true,
          ),
          child: MaterialApp(
            key: const ValueKey('approved_milestone_app'),
            theme: GtTheme.light(),
            home: MilestoneDetailScreen(
              session: session,
              workspace: workspace,
              milestoneId: 'ms-1',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('MILESTONE APPROVED'), findsOneWidget);
      expect(find.text('Well structured architecture.'), findsOneWidget);
    },
  );

  testWidgets('Focus screen starts, pauses, resumes, and finishes session', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final backend = _FakeBackend();
    final session = _buildSession(backend, onboardingCompleted: true);
    await session.signIn(
      email: 'mariam.adel@university.edu',
      password: 'valid_long_passphrase_2026',
    );
    final workspace = WorkspaceController(session);
    await workspace.ensureLoaded();

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(412, 915),
          disableAnimations: true,
        ),
        child: MaterialApp(
          theme: GtTheme.light(),
          home: FocusScreen(session: session, workspace: workspace),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start focus session'));
    await tester.pumpAndSettle();
    expect(find.text('SESSION RUNNING'), findsOneWidget);

    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();
    expect(find.text('SESSION PAUSED'), findsOneWidget);

    await tester.tap(find.text('Resume'));
    await tester.pumpAndSettle();
    expect(find.text('SESSION RUNNING'), findsOneWidget);

    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(find.text('READY TO FOCUS'), findsOneWidget);
    expect(find.text('Finished'), findsOneWidget);
  });

  testWidgets(
    'Focus screen selects and manages two simultaneous active sessions independently',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final backend = _FakeBackend();
      backend.focusSessions.addAll([
        backend._makeFocusPayload(
          id: 'focus-2',
          taskId: 'task-2',
          state: 'running',
        ),
        backend._makeFocusPayload(
          id: 'focus-1',
          taskId: 'task-1',
          state: 'running',
        ),
      ]);

      final session = _buildSession(backend, onboardingCompleted: true);
      await session.signIn(
        email: 'mariam.adel@university.edu',
        password: 'valid_long_passphrase_2026',
      );
      final workspace = WorkspaceController(session);
      await workspace.ensureLoaded();

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(412, 915),
            disableAnimations: true,
          ),
          child: MaterialApp(
            theme: GtTheme.light(),
            home: FocusScreen(session: session, workspace: workspace),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Both simultaneous active sessions are listed and selectable.
      expect(find.text('ACTIVE SESSIONS (2)'), findsOneWidget);
      expect(
        find.byKey(const Key('active_focus_card_focus-2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('active_focus_card_focus-1')),
        findsOneWidget,
      );
      expect(workspace.activeFocusSession?.id, 'focus-2');

      // Select focus-1 and pause only focus-1; focus-2 must stay running.
      await tester.tap(find.byKey(const Key('active_focus_card_focus-1')));
      await tester.pumpAndSettle();
      expect(workspace.activeFocusSession?.id, 'focus-1');

      await tester.tap(find.text('Pause'));
      await tester.pumpAndSettle();
      expect(backend.focusActions, ['pause:focus-1']);
      expect(find.text('SESSION PAUSED'), findsOneWidget);
      expect(workspace.activeFocusSessions.length, 2);
      expect(
        workspace.focusSessions.firstWhere((s) => s.id == 'focus-2').state.name,
        'running',
      );

      // Select focus-2 and finish only focus-2; paused focus-1 stays active.
      await tester.tap(find.byKey(const Key('active_focus_card_focus-2')));
      await tester.pumpAndSettle();
      expect(find.text('SESSION RUNNING'), findsOneWidget);

      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();
      expect(backend.focusActions, ['pause:focus-1', 'finish:focus-2']);
      expect(find.text('ACTIVE SESSIONS (1)'), findsOneWidget);
      expect(workspace.activeFocusSession?.id, 'focus-1');
      expect(find.text('SESSION PAUSED'), findsOneWidget);
      expect(find.text('Finished'), findsOneWidget);

      // Resume remaining active session focus-1.
      await tester.tap(find.text('Resume'));
      await tester.pumpAndSettle();
      expect(backend.focusActions, [
        'pause:focus-1',
        'finish:focus-2',
        'resume:focus-1',
      ]);
      expect(find.text('SESSION RUNNING'), findsOneWidget);
    },
  );

  testWidgets(
    'Focus screen starts another concurrent session (unlinked and task-linked) via Start another sheet',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final backend = _FakeBackend();
      backend.focusSessions.add(
        backend._makeFocusPayload(
          id: 'focus-existing',
          taskId: 'task-1',
          state: 'running',
        ),
      );

      final session = _buildSession(backend, onboardingCompleted: true);
      await session.signIn(
        email: 'mariam.adel@university.edu',
        password: 'valid_long_passphrase_2026',
      );
      final workspace = WorkspaceController(session);
      await workspace.ensureLoaded();

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(412, 915),
            disableAnimations: true,
          ),
          child: MaterialApp(
            theme: GtTheme.light(),
            home: FocusScreen(session: session, workspace: workspace),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ACTIVE SESSIONS (1)'), findsOneWidget);
      expect(workspace.activeFocusSession?.id, 'focus-existing');

      // 1. Open Start another sheet and start an optional unlinked session.
      await tester.tap(find.text('Start another'));
      await tester.pumpAndSettle();
      expect(find.text('Start another focus session'), findsOneWidget);

      await tester.tap(find.text('Start session'));
      await tester.pumpAndSettle();

      expect(backend.focusActions, ['start:focus-1:unlinked']);
      expect(find.text('ACTIVE SESSIONS (2)'), findsOneWidget);
      expect(workspace.activeFocusSession?.id, 'focus-1');
      expect(find.text('Unlinked focus session'), findsOneWidget);
      expect(
        find.byKey(const Key('active_focus_card_focus-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('active_focus_card_focus-existing')),
        findsOneWidget,
      );
      expect(
        workspace.focusSessions
            .firstWhere((s) => s.id == 'focus-existing')
            .state
            .name,
        'running',
      );

      // 2. Open Start another sheet again and start a task-linked session.
      await tester.tap(find.text('Start another'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButtonFormField<String?>).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Draft database migration script').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Start session'));
      await tester.pumpAndSettle();

      expect(backend.focusActions, [
        'start:focus-1:unlinked',
        'start:focus-2:task-2',
      ]);
      expect(find.text('ACTIVE SESSIONS (3)'), findsOneWidget);
      expect(workspace.activeFocusSession?.id, 'focus-2');
      expect(
        find.byKey(const Key('active_focus_card_focus-2')),
        findsOneWidget,
      );
      expect(
        workspace.focusSessions.firstWhere((s) => s.id == 'focus-1').state.name,
        'running',
      );
      expect(
        workspace.focusSessions
            .firstWhere((s) => s.id == 'focus-existing')
            .state
            .name,
        'running',
      );
    },
  );
}
