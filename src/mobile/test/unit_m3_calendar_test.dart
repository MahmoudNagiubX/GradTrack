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
import 'package:gradtrack_mobile/ui/screens/calendar_screen.dart';
import 'package:gradtrack_mobile/ui/screens/milestone_detail_screen.dart';
import 'package:gradtrack_mobile/ui/screens/task_detail_sheet.dart';
import 'package:gradtrack_mobile/ui/widgets/gt_illustrations.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _CalendarFakeBackend {
  final List<DateTime> requestedStartDates = [];
  final List<String> requestedCalendarPaths = [];
  bool failNextMonthQuery = false;
  List<Map<String, dynamic>> notifications = const [];

  late final DateTime now = DateTime.now();
  late final DateTime nextMonth = DateTime(now.year, now.month + 1, 14, 15);
  late final DateTime currentDue = DateTime(now.year, now.month, 10, 14);
  late final DateTime pastMonth = DateTime(now.year, now.month - 2, 5, 14);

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
            {
              'id': 'team-2',
              'name': 'Team Borealis',
              'supervisor_id': 'u-sup',
              'created_at': '2026-10-05T08:00:00Z',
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
      if (path == '/teams/team-1/progress' ||
          path == '/teams/team-2/progress') {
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
              'overdue': 0,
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
              'id': 'ms-known',
              'team_id': 'team-1',
              'name': 'Known Milestone',
              'description': 'Real milestone',
              'due_at': nextMonth.toUtc().toIso8601String(),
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
              'id': 'task-known',
              'team_id': 'team-1',
              'title': 'Prepare sensor enclosure',
              'description': 'CAD export',
              'status': 'todo',
              'priority': 'high',
              'created_by': 'u-leader',
              'assignee_id': 'u-leader',
              'updated_by': 'u-leader',
              'completed_by': null,
              'due_at': currentDue.toUtc().toIso8601String(),
              'estimated_minutes': 45,
              'milestone_id': 'ms-known',
              'parent_task_id': null,
              'completed_at': null,
              'created_at': '2026-11-20T08:00:00Z',
              'updated_at': '2026-11-20T08:00:00Z',
            },
          ]),
          200,
        );
      }
      if (path == '/teams/team-1/tasks/task-known') {
        return http.Response(
          jsonEncode({
            'id': 'task-known',
            'team_id': 'team-1',
            'title': 'Prepare sensor enclosure',
            'description': 'CAD export',
            'status': 'todo',
            'priority': 'high',
            'created_by': 'u-leader',
            'assignee_id': 'u-leader',
            'updated_by': 'u-leader',
            'completed_by': null,
            'due_at': currentDue.toUtc().toIso8601String(),
            'estimated_minutes': 45,
            'milestone_id': 'ms-known',
            'parent_task_id': null,
            'completed_at': null,
            'created_at': '2026-11-20T08:00:00Z',
            'updated_at': '2026-11-20T08:00:00Z',
            'checklist_items': [],
          }),
          200,
        );
      }
      if (path.startsWith('/teams/team-1/tasks/task-known/')) {
        return http.Response(jsonEncode([]), 200);
      }
      if (path == '/teams/team-2/milestones' || path == '/teams/team-2/tasks') {
        return http.Response(jsonEncode([]), 200);
      }
      if (path == '/teams/team-1/calendar' ||
          path == '/teams/team-2/calendar') {
        final startAt = DateTime.parse(
          request.url.queryParameters['start_at']!,
        );
        requestedStartDates.add(startAt);
        requestedCalendarPaths.add(path);
        if (failNextMonthQuery) {
          failNextMonthQuery = false;
          return http.Response(
            jsonEncode({'detail': 'Temporary backend outage'}),
            503,
          );
        }
        final endAt = DateTime.parse(request.url.queryParameters['end_at']!);
        final sourceItems = path == '/teams/team-2/calendar'
            ? <Map<String, dynamic>>[
                {
                  'kind': 'task',
                  'id': 'task-team2-past',
                  'team_id': 'team-2',
                  'title': 'Team-2 Past Audit',
                  'due_at': pastMonth.toUtc().toIso8601String(),
                  'status': 'todo',
                  'priority': 'medium',
                  'assignee_id': 'u-leader',
                  'milestone_id': null,
                  'parent_task_id': null,
                },
              ]
            : <Map<String, dynamic>>[
                {
                  'kind': 'task',
                  'id': 'task-past-1',
                  'team_id': 'team-1',
                  'title': 'Team-1 Past Audit',
                  'due_at': pastMonth.toUtc().toIso8601String(),
                  'status': 'todo',
                  'priority': 'medium',
                  'assignee_id': 'u-leader',
                  'milestone_id': null,
                  'parent_task_id': null,
                },
                {
                  'kind': 'task',
                  'id': 'task-known',
                  'team_id': 'team-1',
                  'title': 'Prepare sensor enclosure',
                  'due_at': currentDue.toUtc().toIso8601String(),
                  'status': 'todo',
                  'priority': 'high',
                  'assignee_id': 'u-leader',
                  'milestone_id': 'ms-known',
                  'parent_task_id': null,
                },
                {
                  'kind': 'milestone',
                  'id': 'ms-known',
                  'team_id': 'team-1',
                  'title': 'Known Milestone',
                  'due_at': nextMonth.toUtc().toIso8601String(),
                  'deadline_status': 'upcoming',
                  'review_status': 'not_submitted',
                },
                {
                  'kind': 'task',
                  'id': 'task-missing',
                  'team_id': 'team-1',
                  'title': 'Orphan Stale Task',
                  'due_at': currentDue.toUtc().toIso8601String(),
                  'status': 'todo',
                  'priority': 'low',
                  'assignee_id': 'u-leader',
                  'milestone_id': null,
                  'parent_task_id': null,
                },
                {
                  'kind': 'milestone',
                  'id': 'ms-other-team',
                  'team_id': 'team-other',
                  'title': 'Foreign Team Milestone',
                  'due_at': nextMonth.toUtc().toIso8601String(),
                  'deadline_status': 'upcoming',
                  'review_status': 'not_submitted',
                },
              ];
        final items = sourceItems.where((item) {
          final due = DateTime.parse(item['due_at'] as String).toUtc();
          return !due.isBefore(startAt) && due.isBefore(endAt);
        }).toList();
        return http.Response(jsonEncode(items), 200);
      }
      if (path == '/notifications') {
        return http.Response(jsonEncode(notifications), 200);
      }
      if (path == '/focus-sessions' ||
          path == '/teams/team-1/milestones/ms-known/submissions') {
        return http.Response(jsonEncode([]), 200);
      }
      return http.Response('{"detail":"Not found"}', 404);
    });
  }
}

SessionController _buildSession(_CalendarFakeBackend backend) {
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

  group('Phase M3 Group 3 — CalendarScreen', () {
    testWidgets(
      'CalendarScreen supports month navigation, day selection, Agenda/Month toggle, error retry, and safe target-verified navigation',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final backend = _CalendarFakeBackend();
        final session = _buildSession(backend);
        await session.signIn(
          email: 'lead@university.example',
          password: 'valid_long_passphrase_2026',
        );
        final workspace = WorkspaceController(session);
        await workspace.ensureLoaded();
        // The first load starts 14 days ago, so it covers the whole current month
        // only early in the month. Later, the screen fetches the month once.
        final today = DateTime.now();
        final initialCalls =
            workspace.coversCalendarMonth(DateTime(today.year, today.month))
            ? 1
            : 2;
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
              home: Scaffold(
                body: CalendarScreen(session: session, workspace: workspace),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Prepare sensor enclosure'), findsOneWidget);
        expect(backend.requestedStartDates.length, initialCalls);

        // Tap day 10 in Month view -> filters cleanly to that day, then clear.
        await tester.tap(find.byKey(const Key('calendar_day_10')));
        await tester.pumpAndSettle();
        expect(find.text('Prepare sensor enclosure'), findsOneWidget);
        expect(backend.requestedStartDates.length, initialCalls);

        // Orphan stale task refuses broken modal push and informs user safely.
        await tester.ensureVisible(
          find.byKey(const Key('calendar_item_task-missing')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('calendar_item_task-missing')));
        await tester.pumpAndSettle();
        expect(find.byType(TaskDetailSheet), findsNothing);
        expect(
          find.textContaining('Task details are unavailable'),
          findsOneWidget,
        );

        // Known task opens TaskDetailSheet safely.
        await tester.ensureVisible(
          find.byKey(const Key('calendar_item_task-known')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('calendar_item_task-known')));
        await tester.pumpAndSettle();
        expect(find.byType(TaskDetailSheet), findsOneWidget);
        Navigator.of(tester.element(find.byType(TaskDetailSheet))).pop();
        await tester.pumpAndSettle();

        // Next month with simulated backend failure -> Retry recovers month query.
        backend.failNextMonthQuery = true;
        final initialCalendarCalls = backend.requestedStartDates.length;
        await tester.ensureVisible(
          find.byKey(const Key('calendar_next_month')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('calendar_next_month')));
        await tester.pumpAndSettle();
        expect(backend.requestedStartDates.length, initialCalendarCalls + 1);
        expect(find.text('Retry month'), findsOneWidget);

        await tester.ensureVisible(find.text('Retry month'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Retry month'));
        await tester.pumpAndSettle();
        expect(find.text('Known Milestone'), findsOneWidget);

        // Cross-team milestone item is rejected safely; known milestone opens detail screen.
        ScaffoldMessenger.of(tester.element(find.byType(CalendarScreen)))
            .clearSnackBars();
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('calendar_item_ms-other-team')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('calendar_item_ms-other-team')));
        await tester.pumpAndSettle();
        expect(find.byType(MilestoneDetailScreen), findsNothing);
        expect(find.textContaining('another team context'), findsOneWidget);

        await tester.ensureVisible(
          find.byKey(const Key('calendar_item_ms-known')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('calendar_item_ms-known')));
        await tester.pumpAndSettle();
        expect(find.byType(MilestoneDetailScreen), findsOneWidget);
        Navigator.of(tester.element(find.byType(MilestoneDetailScreen))).pop();
        await tester.pumpAndSettle();

        // Switch to Agenda mode + kind filter + jump back to Today.
        await tester.ensureVisible(
          find.byKey(const Key('calendar_mode_agenda')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('calendar_mode_agenda')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('calendar_filter_milestone')),
        );
        await tester.tap(find.byKey(const Key('calendar_filter_milestone')));
        await tester.pumpAndSettle();
        expect(find.text('Known Milestone'), findsOneWidget);
        expect(find.text('Prepare sensor enclosure'), findsNothing);

        await tester.tap(find.byKey(const Key('calendar_mode_month')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('calendar_today_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('calendar_clear_day')), findsOneWidget);
      },
    );

    testWidgets(
      'CalendarScreen fetches uncovered initial month once on entry and refetches on retained team switch when uncovered',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final backend = _CalendarFakeBackend();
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

        expect(backend.requestedCalendarPaths, ['/teams/team-1/calendar']);

        // Entry with uncovered initialMonth -> loads that month exactly once (not on rebuilds).
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(412, 915),
              disableAnimations: true,
            ),
            child: MaterialApp(
              theme: GtTheme.light(),
              home: Scaffold(
                body: CalendarScreen(
                  session: session,
                  workspace: workspace,
                  initialMonth: backend.pastMonth,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(backend.requestedCalendarPaths, [
          '/teams/team-1/calendar',
          '/teams/team-1/calendar',
        ]);
        expect(find.text('Team-1 Past Audit'), findsOneWidget);

        // Switching to team-2 while CalendarScreen remains mounted triggers
        // team-2 broad refresh + one automatic fetch for the still-uncovered month.
        session.selectTeam('team-2');
        await workspace.ensureLoaded();
        await tester.pumpAndSettle();

        expect(backend.requestedCalendarPaths, [
          '/teams/team-1/calendar',
          '/teams/team-1/calendar',
          '/teams/team-2/calendar',
          '/teams/team-2/calendar',
        ]);
        expect(find.text('Team-2 Past Audit'), findsOneWidget);
        expect(find.text('Team-1 Past Audit'), findsNothing);
      },
    );

    testWidgets(
      'CalendarScreen renders without overflow at 360x800 and 412x915, distinguishes milestones, tasks, and team reminders, and opens reminder details',
      (tester) async {
        final backend = _CalendarFakeBackend();
        final currentMilestoneDue = DateTime(
          backend.now.year,
          backend.now.month,
          12,
          16,
        );
        backend.notifications = [
          {
            'id': 'rem-task-1',
            'kind': 'task_overdue',
            'source_id': 'task-known',
            'team_id': 'team-1',
            'title': 'Sensor enclosure overdue reminder',
            'due_at': backend.currentDue.toUtc().toIso8601String(),
            'is_read': false,
          },
          {
            'id': 'rem-other-team',
            'kind': 'milestone_due_soon',
            'source_id': 'ms-other-team',
            'team_id': 'team-other',
            'title': 'Foreign team reminder should stay hidden',
            'due_at': currentMilestoneDue.toUtc().toIso8601String(),
            'is_read': false,
          },
        ];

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

        for (final size in const [Size(360, 800), Size(412, 915)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            MediaQuery(
              data: MediaQueryData(size: size, disableAnimations: false),
              child: MaterialApp(
                theme: GtTheme.light(),
                home: Scaffold(
                  body: CalendarScreen(session: session, workspace: workspace),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          expect(find.byType(GtScreenTrackBackdrop), findsOneWidget);
          expect(find.byType(GtCanvasBackdrop), findsOneWidget);
          expect(find.text('Milestone'), findsWidgets);
          expect(find.text('Task'), findsWidgets);
          expect(find.text('Reminder'), findsOneWidget);
          expect(
            find.text('Sensor enclosure overdue reminder'),
            findsOneWidget,
          );
          expect(
            find.text('Foreign team reminder should stay hidden'),
            findsNothing,
          );
          for (final filterKey in const [
            Key('calendar_filter_all'),
            Key('calendar_filter_milestone'),
            Key('calendar_filter_task'),
            Key('calendar_filter_reminder'),
          ]) {
            final filterRect = tester.getRect(find.byKey(filterKey));
            expect(filterRect.left, greaterThanOrEqualTo(0));
            expect(
              filterRect.right,
              lessThanOrEqualTo(size.width),
              reason: '$filterKey should fit at $size',
            );
          }

          await tester.tap(find.byKey(const Key('calendar_mode_agenda')));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.tap(find.byKey(const Key('calendar_mode_month')));
          await tester.pumpAndSettle();
        }

        // Empty state with no day selected shows contextual schedule guidance.
        await tester.ensureVisible(
          find.byKey(const Key('calendar_filter_milestone')),
        );
        await tester.tap(find.byKey(const Key('calendar_filter_milestone')));
        await tester.pumpAndSettle();
        expect(find.text('No scheduled items'), findsOneWidget);
        expect(
          find.text('Milestones, task dates, and reminders appear here.'),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('calendar_filter_all')));
        await tester.pumpAndSettle();

        // Filter to Reminders only and tap reminder -> opens linked TaskDetailSheet.
        await tester.ensureVisible(
          find.byKey(const Key('calendar_filter_reminder')),
        );
        await tester.tap(find.byKey(const Key('calendar_filter_reminder')));
        await tester.pumpAndSettle();
        expect(find.text('Task overdue'), findsOneWidget);
        expect(find.byKey(const Key('calendar_item_task-known')), findsNothing);

        await tester.ensureVisible(
          find.byKey(const Key('calendar_reminder_rem-task-1')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('calendar_reminder_rem-task-1')));
        await tester.pumpAndSettle();
        expect(find.byType(TaskDetailSheet), findsOneWidget);
        Navigator.of(tester.element(find.byType(TaskDetailSheet))).pop();
        await tester.pumpAndSettle();

        tester.view.reset();
      },
    );
  });
}
