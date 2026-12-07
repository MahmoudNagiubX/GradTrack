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
import 'package:gradtrack_mobile/ui/screens/milestone_detail_screen.dart';
import 'package:gradtrack_mobile/ui/screens/notifications_screen.dart';
import 'package:gradtrack_mobile/ui/screens/task_detail_sheet.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _NotificationsFakeBackend {
  int markReadCalls = 0;
  bool failMarkRead = false;
  Completer<void>? markReadGate;

  final List<Map<String, dynamic>> reminders = [
    {
      'id': 'rem-task',
      'kind': 'task_overdue',
      'source_id': 'task-1',
      'team_id': 'team-1',
      'title': 'Calibrate power rail',
      'due_at': '2026-12-05T18:00:00Z',
      'is_read': false,
      'read_at': null,
    },
    {
      'id': 'rem-ms',
      'kind': 'milestone_due_soon',
      'source_id': 'ms-1',
      'team_id': 'team-1',
      'title': 'UI Wireframes',
      'due_at': '2026-12-10T23:59:00Z',
      'is_read': true,
      'read_at': '2026-12-06T09:30:00Z',
    },
    {
      'id': 'rem-unknown-kind',
      'kind': 'future_experimental_alert',
      'source_id': 'task-1',
      'team_id': 'team-1',
      'title': 'Unrecognized alert type',
      'due_at': '2026-12-09T10:00:00Z',
      'is_read': false,
      'read_at': null,
    },
    {
      'id': 'rem-missing-target',
      'kind': 'milestone_overdue',
      'source_id': 'ms-gone',
      'team_id': 'team-1',
      'title': 'Stale removed milestone',
      'due_at': '2026-12-01T10:00:00Z',
      'is_read': false,
      'read_at': null,
    },
    {
      'id': 'rem-other-team',
      'kind': 'task_due_soon',
      'source_id': 'task-1',
      'team_id': 'team-2',
      'title': 'Other team reminder',
      'due_at': '2026-12-08T10:00:00Z',
      'is_read': false,
      'read_at': null,
    },
  ];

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
              'total': 1,
              'todo': 1,
              'in_progress': 0,
              'done': 0,
              'overdue': 1,
            },
            'tasks_by_assignee': [],
            'milestones': {
              'total': 1,
              'scheduled': 1,
              'due_soon': 1,
              'overdue': 0,
              'not_submitted': 1,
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
      if (path == '/teams/team-1/milestones') {
        return http.Response(
          jsonEncode([
            {
              'id': 'ms-1',
              'team_id': 'team-1',
              'name': 'UI Wireframes',
              'description': 'Deliver core screens',
              'due_at': '2026-12-10T23:59:00Z',
              'created_at': '2026-10-01T08:00:00Z',
              'updated_at': '2026-10-01T08:00:00Z',
              'deadline_status': 'upcoming',
            },
          ]),
          200,
        );
      }
      if (path == '/teams/team-1/tasks') {
        return http.Response(
          jsonEncode([
            {
              'id': 'task-1',
              'team_id': 'team-1',
              'title': 'Calibrate power rail',
              'description': 'Bench test',
              'status': 'todo',
              'priority': 'high',
              'created_by': 'u-leader',
              'assignee_id': 'u-leader',
              'updated_by': 'u-leader',
              'completed_by': null,
              'due_at': '2026-12-05T18:00:00Z',
              'estimated_minutes': 45,
              'milestone_id': 'ms-1',
              'parent_task_id': null,
              'completed_at': null,
              'created_at': '2026-11-20T08:00:00Z',
              'updated_at': '2026-11-20T08:00:00Z',
            },
          ]),
          200,
        );
      }
      if (path == '/teams/team-1/tasks/task-1') {
        return http.Response(
          jsonEncode({
            'id': 'task-1',
            'team_id': 'team-1',
            'title': 'Calibrate power rail',
            'description': 'Bench test',
            'status': 'todo',
            'priority': 'high',
            'created_by': 'u-leader',
            'assignee_id': 'u-leader',
            'updated_by': 'u-leader',
            'completed_by': null,
            'due_at': '2026-12-05T18:00:00Z',
            'estimated_minutes': 45,
            'milestone_id': 'ms-1',
            'parent_task_id': null,
            'completed_at': null,
            'created_at': '2026-11-20T08:00:00Z',
            'updated_at': '2026-11-20T08:00:00Z',
            'checklist_items': [],
          }),
          200,
        );
      }
      if (path.startsWith('/teams/team-1/tasks/task-1/')) {
        return http.Response(jsonEncode([]), 200);
      }
      if (path == '/notifications' && request.method == 'GET') {
        return http.Response(jsonEncode(reminders), 200);
      }
      final readMatch = RegExp(r'^/notifications/([^/]+)/read$')
          .firstMatch(path);
      if (readMatch != null && request.method == 'POST') {
        markReadCalls++;
        if (markReadGate != null) await markReadGate!.future;
        if (failMarkRead) {
          return http.Response(
            jsonEncode({'detail': 'Could not persist receipt'}),
            500,
          );
        }
        final id = readMatch.group(1)!;
        const readAt = '2026-12-06T12:15:00Z';
        for (final r in reminders) {
          if (r['id'] == id) {
            r['is_read'] = true;
            r['read_at'] = readAt;
          }
        }
        return http.Response(
          jsonEncode({'status': 'ok', 'reminder_id': id, 'read_at': readAt}),
          200,
        );
      }
      if (path == '/teams/team-1/calendar' ||
          path == '/focus-sessions' ||
          path == '/teams/team-1/milestones/ms-1/submissions') {
        return http.Response(jsonEncode([]), 200);
      }
      return http.Response('{"detail":"Not found"}', 404);
    });
  }
}

SessionController _buildSession(_NotificationsFakeBackend backend) {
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

  group('Phase M3 Group 4 — NotificationsScreen', () {
    testWidgets(
      'NotificationsScreen filters All/Unread/Read, guards duplicate read receipts, and navigates only on recognized source kinds/IDs in current team',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final backend = _NotificationsFakeBackend();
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
              home: NotificationsScreen(session: session, workspace: workspace),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('All (5)'), findsOneWidget);
        expect(find.text('Unread (4)'), findsOneWidget);
        expect(find.text('Read (1)'), findsOneWidget);
        expect(find.text('Reminder'), findsOneWidget);

        // Unrecognized kind refuses navigation safely.
        await tester.ensureVisible(
          find.byKey(const Key('notif_card_rem-unknown-kind')),
        );
        await tester.tap(find.byKey(const Key('notif_card_rem-unknown-kind')));
        await tester.pumpAndSettle();
        expect(find.byType(TaskDetailSheet), findsNothing);
        expect(find.byType(MilestoneDetailScreen), findsNothing);
        expect(
          find.textContaining('does not link to a task or milestone'),
          findsOneWidget,
        );

        // Stale removed target and cross-team target refuse broken navigation safely.
        ScaffoldMessenger.of(tester.element(find.byType(NotificationsScreen)))
            .clearSnackBars();
        await tester.ensureVisible(
          find.byKey(const Key('notif_card_rem-missing-target')),
        );
        await tester.tap(
          find.byKey(const Key('notif_card_rem-missing-target')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(MilestoneDetailScreen), findsNothing);
        expect(
          find.textContaining('Linked milestone is no longer available'),
          findsOneWidget,
        );

        ScaffoldMessenger.of(tester.element(find.byType(NotificationsScreen)))
            .clearSnackBars();
        await tester.ensureVisible(
          find.byKey(const Key('notif_card_rem-other-team')),
        );
        await tester.tap(find.byKey(const Key('notif_card_rem-other-team')));
        await tester.pumpAndSettle();
        expect(find.byType(TaskDetailSheet), findsNothing);
        expect(
          find.textContaining('Switch to that reminder\'s team'),
          findsOneWidget,
        );

        // Valid task reminder opens TaskDetailSheet.
        await tester.ensureVisible(
          find.byKey(const Key('notif_card_rem-task')),
        );
        await tester.tap(find.byKey(const Key('notif_card_rem-task')));
        await tester.pumpAndSettle();
        expect(find.byType(TaskDetailSheet), findsOneWidget);
        Navigator.of(tester.element(find.byType(TaskDetailSheet))).pop();
        await tester.pumpAndSettle();

        // Duplicate Mark read taps are guarded; Read filter shows timestamp receipt.
        backend.markReadGate = Completer<void>();
        await tester.tap(find.byKey(const Key('notif_mark_read_rem-task')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('notif_mark_read_rem-task')));
        await tester.pump();
        expect(backend.markReadCalls, 1);
        backend.markReadGate!.complete();
        backend.markReadGate = null;
        await tester.pumpAndSettle();
        expect(find.text('Unread (3)'), findsOneWidget);
        expect(find.text('Read (2)'), findsOneWidget);

        await tester.ensureVisible(find.byKey(const Key('notif_filter_read')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('notif_filter_read')));
        await tester.pumpAndSettle();
        expect(find.text('Calibrate power rail'), findsOneWidget);
        expect(find.text('UI Wireframes'), findsOneWidget);
        expect(find.textContaining('Read 6 Dec'), findsWidgets);
        expect(
          find.byKey(const Key('notif_card_rem-unknown-kind')),
          findsNothing,
        );

        // Valid milestone reminder opens MilestoneDetailScreen.
        await tester.tap(find.byKey(const Key('notif_card_rem-ms')));
        await tester.pumpAndSettle();
        expect(find.byType(MilestoneDetailScreen), findsOneWidget);
      },
    );
  });
}
