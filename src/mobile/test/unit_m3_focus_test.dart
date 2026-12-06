import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gradtrack_mobile/core/config/app_config.dart';
import 'package:gradtrack_mobile/core/network/api_client.dart';
import 'package:gradtrack_mobile/core/storage/preferences_storage.dart';
import 'package:gradtrack_mobile/core/storage/token_storage.dart';
import 'package:gradtrack_mobile/core/theme/gt_theme.dart';
import 'package:gradtrack_mobile/state/session_controller.dart';
import 'package:gradtrack_mobile/state/workspace_controller.dart';
import 'package:gradtrack_mobile/ui/screens/focus_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _FocusEdgeFakeBackend {
  int startCalls = 0;
  bool failStart = true;
  bool failFocusList = false;
  Completer<void>? startGate;
  final List<Map<String, dynamic>> sessions = [];

  http.Client createClient() {
    return MockClient((request) async {
      final path = request.url.path;
      if (path == '/auth/login' && request.method == 'POST') {
        return http.Response(
          jsonEncode({
            'access_token': 'tok-1',
            'token_type': 'Bearer',
            'expires_in': 900,
          }),
          200,
        );
      }
      if (path == '/auth/me') {
        return http.Response(
          jsonEncode({
            'id': 'u-leader',
            'email': 'lead@university.example',
            'display_name': 'Team Lead',
            'system_role': 'student',
            'student_number': '202300100',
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
              'supervisor_id': 'u-sup',
              'created_at': '2026-10-01T08:00:00Z',
              'members': [
                {
                  'user_id': 'u-leader',
                  'role': 'leader',
                  'display_name': 'Team Lead',
                  'has_avatar': false,
                },
              ],
            },
          ]),
          200,
        );
      }
      if (path == '/teams/team-1/progress') {
        return http.Response(
          jsonEncode({
            'team_id': 'team-1',
            'team_name': 'Team Helios',
            'as_of': '2026-12-06T12:00:00Z',
            'tasks': {
              'total': 0,
              'todo': 0,
              'in_progress': 0,
              'done': 0,
              'overdue': 0,
            },
            'tasks_by_assignee': [],
            'milestones': {
              'total': 0,
              'scheduled': 0,
              'due_soon': 0,
              'overdue': 0,
              'not_submitted': 0,
              'pending_review': 0,
              'returned': 0,
              'approved': 0,
            },
            'late_submissions': 0,
            'upcoming': [],
          }),
          200,
        );
      }
      if (path == '/focus-sessions' && request.method == 'GET') {
        if (failFocusList) {
          return http.Response(
            jsonEncode({'detail': 'Focus history unavailable'}),
            503,
          );
        }
        return http.Response(jsonEncode(sessions), 200);
      }
      if (path == '/focus-sessions' && request.method == 'POST') {
        startCalls++;
        if (startGate != null) await startGate!.future;
        if (failStart) {
          return http.Response(
            jsonEncode({'detail': 'Could not create focus session'}),
            500,
          );
        }
        final nowIso = DateTime.now().toUtc().toIso8601String();
        final created = {
          'id': 'focus-1',
          'user_id': 'u-leader',
          'task_id': null,
          'state': 'running',
          'started_at': DateTime.now()
              .toUtc()
              .subtract(const Duration(seconds: 1))
              .toIso8601String(),
          'paused_at': null,
          'finished_at': null,
          'active_duration_microseconds': 1000000,
          'active_duration_seconds': 1.0,
          'created_at': nowIso,
          'updated_at': nowIso,
        };
        sessions.insert(0, created);
        return http.Response(jsonEncode(created), 201);
      }
      if (path == '/teams/team-1/milestones' ||
          path == '/teams/team-1/tasks' ||
          path == '/teams/team-1/calendar' ||
          path == '/notifications') {
        return http.Response(jsonEncode([]), 200);
      }
      return http.Response('{"detail":"Not found"}', 404);
    });
  }
}

SessionController _buildSession(_FocusEdgeFakeBackend backend) {
  late SessionController session;
  final client = ApiClient(
    baseUrl: 'http://127.0.0.1:8000',
    httpClient: backend.createClient(),
    onUnauthorized: () => session.handleUnauthorized(),
  );
  session = SessionController(
    initialConfig: const AppConfig(apiBaseUrl: 'http://127.0.0.1:8000'),
    tokenStorage: MemoryTokenStorage(),
    preferencesStorage: MemoryPreferencesStorage(onboardingCompleted: true),
    apiClient: client,
  );
  return session;
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('Phase M3 Group 5 — FocusScreen error & duplicate-tap guards', () {
    testWidgets(
      'FocusScreen keeps Ready state on failed start, blocks duplicate in-flight start requests, and surfaces refresh errors cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final backend = _FocusEdgeFakeBackend();
        final session = _buildSession(backend);
        await session.signIn(
          email: 'lead@university.example',
          password: 'valid_long_passphrase_2026',
        );
        final workspace = WorkspaceController(session);
        await workspace.ensureLoaded();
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
            child: MaterialApp(
              theme: GtTheme.light(),
              home: FocusScreen(session: session, workspace: workspace),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Failed POST /focus-sessions shows error banner and keeps READY TO FOCUS (no fake running state).
        await tester.tap(find.text('Start focus session'));
        await tester.pumpAndSettle();
        expect(find.text('READY TO FOCUS'), findsOneWidget);
        expect(find.text('SESSION RUNNING'), findsNothing);
        expect(
          find.textContaining('Could not create focus session'),
          findsOneWidget,
        );

        // 2. Duplicate taps while start request is in flight fire only once.
        backend.failStart = false;
        backend.startGate = Completer<void>();
        backend.startCalls = 0;
        await tester.tap(find.byKey(const Key('focus_start_button')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('focus_start_button')));
        await tester.pump();
        expect(backend.startCalls, 1);
        backend.startGate!.complete();
        backend.startGate = null;
        await tester.pumpAndSettle();
        expect(find.text('SESSION RUNNING'), findsOneWidget);

        // 3. Pull-to-refresh error catches ApiException safely into banner.
        backend.failFocusList = true;
        await tester.fling(find.byType(ListView), const Offset(0, 300), 800);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Focus history unavailable'),
          findsOneWidget,
        );
      },
    );
  });
}
