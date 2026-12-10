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
import 'package:gradtrack_mobile/ui/screens/supervisor_workspace_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _SupervisorFakeBackend {
  int createMilestoneCount = 0;
  int updateDeadlineCount = 0;
  int reviewPostCount = 0;
  int downloadCount = 0;
  String? lastReviewDecision;
  String? lastReviewFeedback;
  String? lastCreatedMilestoneName;
  bool failSubmissionsHistoryOnce = false;

  final List<Map<String, dynamic>> teams = [
    {
      'id': 'team-1',
      'name': 'Autonomous Campus Rover & Telemetry Engineering Team',
      'supervisor_id': 'u-sup',
      'created_at': '2026-10-01T08:00:00Z',
      'members': [
        {
          'user_id': 'u-lead',
          'role': 'leader',
          'display_name': 'Amira Hassan',
          'has_avatar': false,
        },
        {
          'user_id': 'u-mem',
          'role': 'member',
          'display_name': 'Omar El-Sayed',
          'has_avatar': false,
        },
      ],
    },
    {
      'id': 'team-2',
      'name': 'Solar Microgrid Monitor',
      'supervisor_id': 'u-sup',
      'created_at': '2026-10-02T08:00:00Z',
      'members': [
        {
          'user_id': 'u-lead-2',
          'role': 'leader',
          'display_name': 'Nourhan Adel',
          'has_avatar': false,
        },
      ],
    },
  ];

  final Map<String, List<Map<String, dynamic>>> milestonesByTeam = {
    'team-1': [
      {
        'id': 'ms-prop',
        'team_id': 'team-1',
        'name': 'Project Proposal & Scope Definition',
        'description': 'Initial architecture, budget, and risk analysis.',
        'due_at': '2026-10-20T23:59:00Z',
        'created_by': 'u-sup',
        'created_at': '2026-10-02T10:00:00Z',
        'updated_at': '2026-10-02T10:00:00Z',
        'deadline_status': 'scheduled',
      },
      {
        'id': 'ms-srs',
        'team_id': 'team-1',
        'name': 'System Requirements Specification (SRS) & Wiring Plan',
        'description':
            'Functional requirements, motor safety limits, and schematic.',
        'due_at': '2026-12-01T23:59:00Z',
        'created_by': 'u-sup',
        'created_at': '2026-10-15T10:00:00Z',
        'updated_at': '2026-10-15T10:00:00Z',
        'deadline_status': 'overdue',
      },
    ],
    'team-2': [
      {
        'id': 'ms-t2-1',
        'team_id': 'team-2',
        'name': 'Inverter Bench Test',
        'description': 'Measure efficiency across resistive loads.',
        'due_at': '2026-12-18T23:59:00Z',
        'created_by': 'u-sup',
        'created_at': '2026-11-01T10:00:00Z',
        'updated_at': '2026-11-01T10:00:00Z',
        'deadline_status': 'due_soon',
      },
    ],
  };

  final Map<String, List<Map<String, dynamic>>> submissionsByMilestone = {
    'ms-prop': [
      {
        'id': 'ver-prop-1',
        'submission_id': 'sub-prop',
        'milestone_id': 'ms-prop',
        'team_id': 'team-1',
        'version_number': 1,
        'submitted_by': 'u-lead',
        'submitted_at': '2026-10-18T11:00:00Z',
        'deadline_at_submission': '2026-10-20T23:59:00Z',
        'is_late': false,
        'source_type': 'file',
        'original_filename': 'proposal_v1.txt',
        'file_size_bytes': 120,
        'media_type': 'text/plain',
        'url': null,
        'review_status': 'returned',
      },
      {
        'id': 'ver-prop-2',
        'submission_id': 'sub-prop',
        'milestone_id': 'ms-prop',
        'team_id': 'team-1',
        'version_number': 2,
        'submitted_by': 'u-mem',
        'submitted_at': '2026-10-19T16:30:00Z',
        'deadline_at_submission': '2026-10-20T23:59:00Z',
        'is_late': false,
        'source_type': 'link',
        'original_filename': null,
        'file_size_bytes': null,
        'media_type': null,
        'url': 'https://example.org/submissions/proposal-v2',
        'review_status': 'approved',
      },
    ],
    'ms-srs': [
      {
        'id': 'ver-srs-1',
        'submission_id': 'sub-srs',
        'milestone_id': 'ms-srs',
        'team_id': 'team-1',
        'version_number': 1,
        'submitted_by': 'u-lead',
        'submitted_at': '2026-12-02T09:15:00Z',
        'deadline_at_submission': '2026-12-01T23:59:00Z',
        'is_late': true,
        'source_type': 'file',
        'original_filename': 'srs_v1.txt',
        'file_size_bytes': 96,
        'media_type': 'text/plain',
        'url': null,
        'review_status': 'returned',
      },
      {
        'id': 'ver-srs-2',
        'submission_id': 'sub-srs',
        'milestone_id': 'ms-srs',
        'team_id': 'team-1',
        'version_number': 2,
        'submitted_by': 'u-lead',
        'submitted_at': '2026-12-04T14:20:00Z',
        'deadline_at_submission': '2026-12-01T23:59:00Z',
        'is_late': true,
        'source_type': 'file',
        'original_filename': 'srs_v2_revised.txt',
        'file_size_bytes': 142,
        'media_type': 'text/plain',
        'url': null,
        'review_status': 'pending_review',
      },
    ],
    'ms-t2-1': [],
  };

  final Map<String, Map<String, dynamic>> reviewsByVersion = {
    'ver-prop-1': {
      'id': 'rev-prop-1',
      'version_id': 'ver-prop-1',
      'reviewer_id': 'u-sup',
      'decision': 'returned',
      'feedback': 'Clarify the power budget section.',
      'reviewed_at': '2026-10-18T18:00:00Z',
    },
    'ver-prop-2': {
      'id': 'rev-prop-2',
      'version_id': 'ver-prop-2',
      'reviewer_id': 'u-sup',
      'decision': 'approved',
      'feedback': 'Approved with clear safety constraints.',
      'reviewed_at': '2026-10-20T09:00:00Z',
    },
    'ver-srs-1': {
      'id': 'rev-srs-1',
      'version_id': 'ver-srs-1',
      'reviewer_id': 'u-sup',
      'decision': 'returned',
      'feedback': 'Add the E-stop wiring diagram and pin table.',
      'reviewed_at': '2026-12-03T10:00:00Z',
    },
  };

  final List<Map<String, dynamic>> pendingReviews = [
    {
      'id': 'ver-srs-2',
      'submission_id': 'sub-srs',
      'milestone_id': 'ms-srs',
      'team_id': 'team-1',
      'version_number': 2,
      'submitted_by': 'u-lead',
      'submitted_at': '2026-12-04T14:20:00Z',
      'deadline_at_submission': '2026-12-01T23:59:00Z',
      'is_late': true,
      'source_type': 'file',
      'original_filename': 'srs_v2_revised.txt',
      'file_size_bytes': 142,
      'media_type': 'text/plain',
      'url': null,
      'review_status': 'pending_review',
      'team_name': 'Autonomous Campus Rover & Telemetry Engineering Team',
      'milestone_name': 'System Requirements Specification (SRS) & Wiring Plan',
      'submitter_name': 'Amira Hassan',
    },
  ];

  int _approvedCountFor(String teamId) {
    final milestones = milestonesByTeam[teamId] ?? const [];
    var approved = 0;
    for (final m in milestones) {
      final subs = submissionsByMilestone[m['id']] ?? const [];
      if (subs.isNotEmpty && subs.last['review_status'] == 'approved') {
        approved++;
      }
    }
    return approved;
  }

  http.Client createClient() {
    return MockClient((request) async {
      final path = request.url.path;

      if (path == '/auth/login' && request.method == 'POST') {
        return http.Response(
          jsonEncode({
            'access_token': 'tok-sup',
            'token_type': 'Bearer',
            'expires_in': 900,
          }),
          200,
        );
      }
      if (path == '/auth/me') {
        return http.Response(
          jsonEncode({
            'id': 'u-sup',
            'email': 'supervisor@university.edu',
            'display_name': 'Dr. Tariq Hassan',
            'system_role': 'supervisor',
            'has_avatar': false,
          }),
          200,
        );
      }
      if (path == '/teams') {
        return http.Response(jsonEncode(teams), 200);
      }
      if (path == '/supervisor/submissions/pending' &&
          request.method == 'GET') {
        return http.Response(jsonEncode(pendingReviews), 200);
      }

      final progressMatch = RegExp(r'^/teams/([^/]+)/progress$')
          .firstMatch(path);
      if (progressMatch != null && request.method == 'GET') {
        final teamId = progressMatch.group(1)!;
        final milestones = milestonesByTeam[teamId] ?? const [];
        final approved = _approvedCountFor(teamId);
        return http.Response(
          jsonEncode({
            'team_id': teamId,
            'team_name': teamId == 'team-1'
                ? teams[0]['name']
                : teams[1]['name'],
            'as_of': '2026-12-08T10:00:00Z',
            'tasks': {
              'total': 4,
              'todo': 1,
              'in_progress': 1,
              'done': 2,
              'overdue': 0,
            },
            'tasks_by_assignee': [],
            'milestones': {
              'total': milestones.length,
              'scheduled': milestones.length,
              'due_soon': teamId == 'team-2' ? 1 : 0,
              'overdue': teamId == 'team-1' ? 1 : 0,
              'not_submitted': teamId == 'team-2' ? 1 : 0,
              'pending_review': pendingReviews
                  .where((p) => p['team_id'] == teamId)
                  .length,
              'returned': 0,
              'approved': approved,
            },
            'late_submissions': teamId == 'team-1' ? 1 : 0,
            'upcoming': [],
          }),
          200,
        );
      }

      final milestonesListMatch = RegExp(r'^/teams/([^/]+)/milestones$')
          .firstMatch(path);
      if (milestonesListMatch != null) {
        final teamId = milestonesListMatch.group(1)!;
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode(milestonesByTeam[teamId] ?? const []),
            200,
          );
        }
        if (request.method == 'POST') {
          createMilestoneCount++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          lastCreatedMilestoneName = body['name'] as String;
          final created = {
            'id': 'ms-new-$createMilestoneCount',
            'team_id': teamId,
            'name': body['name'],
            'description': body['description'],
            'due_at': body['due_at'],
            'created_by': 'u-sup',
            'created_at': '2026-12-08T10:00:00Z',
            'updated_at': '2026-12-08T10:00:00Z',
            'deadline_status': 'scheduled',
          };
          milestonesByTeam[teamId] = [
            ...(milestonesByTeam[teamId] ?? const []),
            created,
          ];
          submissionsByMilestone[created['id'] as String] = [];
          return http.Response(jsonEncode(created), 201);
        }
      }

      final milestonePatchMatch = RegExp(r'^/teams/([^/]+)/milestones/([^/]+)$')
          .firstMatch(path);
      if (milestonePatchMatch != null && request.method == 'PATCH') {
        updateDeadlineCount++;
        final teamId = milestonePatchMatch.group(1)!;
        final milestoneId = milestonePatchMatch.group(2)!;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final list = milestonesByTeam[teamId] ?? [];
        for (var i = 0; i < list.length; i++) {
          if (list[i]['id'] == milestoneId) {
            list[i] = {
              ...list[i],
              'due_at': body['due_at'],
              'deadline_status': 'scheduled',
            };
            return http.Response(jsonEncode(list[i]), 200);
          }
        }
        return http.Response('{"detail":"Milestone not found"}', 404);
      }

      final subsMatch = RegExp(
        r'^/teams/([^/]+)/milestones/([^/]+)/submissions$',
      ).firstMatch(path);
      if (subsMatch != null && request.method == 'GET') {
        if (failSubmissionsHistoryOnce) {
          failSubmissionsHistoryOnce = false;
          return http.Response(
            jsonEncode({'detail': 'Temporary submission read error'}),
            503,
          );
        }
        final msId = subsMatch.group(2)!;
        return http.Response(
          jsonEncode(submissionsByMilestone[msId] ?? const []),
          200,
        );
      }

      final reviewMatch = RegExp(
        r'^/teams/([^/]+)/milestones/([^/]+)/submissions/([^/]+)/review$',
      ).firstMatch(path);
      if (reviewMatch != null) {
        final milestoneId = reviewMatch.group(2)!;
        final versionId = reviewMatch.group(3)!;
        if (request.method == 'GET') {
          final review = reviewsByVersion[versionId];
          if (review == null) {
            return http.Response(
              '{"detail":"Submission version not found"}',
              404,
            );
          }
          return http.Response(jsonEncode(review), 200);
        }
        if (request.method == 'POST') {
          reviewPostCount++;
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final decision = body['decision'] as String;
          final feedback = body['feedback'] as String?;
          lastReviewDecision = decision;
          lastReviewFeedback = feedback;
          final review = {
            'id': 'rev-post-$reviewPostCount',
            'version_id': versionId,
            'reviewer_id': 'u-sup',
            'decision': decision,
            'feedback': feedback,
            'reviewed_at': '2026-12-09T11:00:00Z',
          };
          reviewsByVersion[versionId] = review;
          final subs = submissionsByMilestone[milestoneId] ?? [];
          for (var i = 0; i < subs.length; i++) {
            if (subs[i]['id'] == versionId) {
              subs[i] = {...subs[i], 'review_status': decision};
            }
          }
          pendingReviews.removeWhere((p) => p['id'] == versionId);
          return http.Response(jsonEncode(review), 201);
        }
      }

      final downloadMatch = RegExp(
        r'^/teams/([^/]+)/milestones/([^/]+)/submissions/([^/]+)/download$',
      ).firstMatch(path);
      if (downloadMatch != null && request.method == 'GET') {
        downloadCount++;
        final versionId = downloadMatch.group(3)!;
        final content = versionId == 'ver-prop-1'
            ? 'Proposal v1 private draft'
            : 'SRS v2 private specification text';
        return http.Response.bytes(utf8.encode(content), 200);
      }

      return http.Response('{"detail":"Unhandled route: $path"}', 404);
    });
  }
}

Future<SessionController> _signedInSupervisorSession(
  _SupervisorFakeBackend backend,
) async {
  final client = ApiClient(
    baseUrl: 'http://127.0.0.1:8000',
    tokenProvider: () => 'tok-sup',
    onUnauthorized: () async {},
    httpClient: backend.createClient(),
  );
  final session = SessionController(
    initialConfig: const AppConfig(
      apiBaseUrl: 'http://127.0.0.1:8000',
      allowRuntimeApiUrlOverride: false,
    ),
    tokenStorage: MemoryTokenStorage(),
    preferencesStorage: MemoryPreferencesStorage(onboardingCompleted: true),
    apiClient: client,
  );
  await session.signIn(
    email: 'supervisor@university.edu',
    password: 'valid_long_passphrase_2026',
  );
  return session;
}

Widget _wrapScreen(
  SessionController session, {
  Size size = const Size(360, 740),
}) {
  return MediaQuery(
    data: MediaQueryData(size: size, disableAnimations: true),
    child: MaterialApp(
      theme: GtTheme.light(),
      home: SupervisorWorkspaceScreen(session: session),
    ),
  );
}

Future<void> _scrollTo(
  WidgetTester tester,
  Finder finder, {
  double delta = 220,
}) async {
  await tester.scrollUntilVisible(
    finder,
    delta,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
    'Supervisor workspace renders compact phone layout, switches teams, and inspects prior submission versions and feedback',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final backend = _SupervisorFakeBackend();
      final session = await _signedInSupervisorSession(backend);
      addTearDown(session.dispose);

      await tester.pumpWidget(_wrapScreen(session));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('SUPERVISOR WORKSPACE'), findsOneWidget);
      await tester.tap(find.byKey(const Key('supervisor_profile_button')));
      await tester.pumpAndSettle();
      expect(find.text('Profile'), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('SUPERVISOR WORKSPACE'), findsOneWidget);
      expect(find.text('Hello, Dr.'), findsOneWidget);
      expect(find.text('Students · 2'), findsOneWidget);
      expect(find.text('Amira Hassan'), findsWidgets);
      expect(find.text('Leader'), findsOneWidget);
      expect(find.text('Omar El-Sayed'), findsOneWidget);
      expect(find.text('Milestones · 2'), findsOneWidget);
      expect(find.text('1/2 milestones · 2/4 tasks'), findsOneWidget);

      // Open submission history from the approved milestone to verify prior
      // returned v1 + feedback AND approved v2 + feedback + file download.
      await tester.ensureVisible(
        find.byKey(const Key('supervisor_milestone_submissions_ms-prop')),
      );
      await tester.tap(
        find.byKey(const Key('supervisor_milestone_submissions_ms-prop')),
      );
      await tester.pumpAndSettle();

      expect(find.text('SUBMISSION HISTORY'), findsOneWidget);
      expect(
        find.text('https://example.org/submissions/proposal-v2'),
        findsOneWidget,
      );
      expect(
        find.text('Approved with clear safety constraints.'),
        findsOneWidget,
      );
      expect(find.text('Clarify the power budget section.'), findsOneWidget);
      expect(find.text('RETURNED · SUPERVISOR FEEDBACK'), findsOneWidget);
      expect(find.text('APPROVED · SUPERVISOR REVIEW'), findsOneWidget);

      // Authorized download of prior v1 file inside history sheet.
      await tester.scrollUntilVisible(
        find.byKey(const Key('history_download_ver-prop-1')),
        180,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('history_download_ver-prop-1')));
      await tester.pumpAndSettle();
      expect(backend.downloadCount, 1);
      expect(find.text('Proposal v1 private draft'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // Close sheet.
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      // Switch to Team 2 via the assigned-team dropdown.
      await _scrollTo(
        tester,
        find.byKey(const Key('supervisor_team_selector_team-1')),
        delta: -220,
      );
      await tester.tap(
        find.byKey(const Key('supervisor_team_selector_team-1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Solar Microgrid Monitor').last);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Students · 1'), findsOneWidget);
      expect(find.text('Nourhan Adel'), findsOneWidget);
      expect(find.text('Inverter Bench Test'), findsOneWidget);
      expect(find.text('0/1 milestones · 2/4 tasks'), findsOneWidget);
    },
  );

  testWidgets(
    'Pending review card inspects prior returned feedback, downloads deliverable, validates empty return, and approves submission',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final backend = _SupervisorFakeBackend();
      final session = await _signedInSupervisorSession(backend);
      addTearDown(session.dispose);

      await tester.pumpWidget(_wrapScreen(session, size: const Size(390, 844)));
      await tester.pumpAndSettle();

      // Inspect prior versions right from the pending v2 review card,
      // verifying retry on a transient history read failure first.
      backend.failSubmissionsHistoryOnce = true;
      await _scrollTo(
        tester,
        find.byKey(const Key('pending_history_ver-srs-2')),
      );
      expect(find.text('Prior versions (v1–v1)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('pending_history_ver-srs-2')));
      await tester.pumpAndSettle();
      expect(find.text('Could not load submissions'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();

      expect(
        find.text('Add the E-stop wiring diagram and pin table.'),
        findsOneWidget,
      );
      expect(find.text('srs_v2_revised.txt · 142 B'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      // Download pending submission file via showGtDownloadedFileDialog.
      await tester.ensureVisible(
        find.byKey(const Key('pending_download_ver-srs-2')),
      );
      await tester.tap(find.byKey(const Key('pending_download_ver-srs-2')));
      await tester.pumpAndSettle();
      expect(backend.downloadCount, 1);
      expect(find.text('SRS v2 private specification text'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // Return dialog validates empty feedback before submitting.
      await tester.ensureVisible(
        find.byKey(const Key('pending_return_ver-srs-2')),
      );
      await tester.tap(find.byKey(const Key('pending_return_ver-srs-2')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('supervisor_confirm_return_button')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Enter feedback before returning.'), findsOneWidget);
      expect(backend.reviewPostCount, 0);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      // Approve submission updates pending queue and team progress.
      await tester.ensureVisible(
        find.byKey(const Key('pending_approve_ver-srs-2')),
      );
      await tester.tap(find.byKey(const Key('pending_approve_ver-srs-2')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('supervisor_confirm_approve_button')),
      );
      await tester.pumpAndSettle();

      expect(backend.reviewPostCount, 1);
      expect(backend.lastReviewDecision, 'approved');
      expect(find.text('Review queue clear'), findsOneWidget);
      expect(find.text('2/2 milestones · 2/4 tasks'), findsOneWidget);
    },
  );

  testWidgets(
    'Supervisor can validate and create a milestone and update a milestone deadline',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final backend = _SupervisorFakeBackend();
      final session = await _signedInSupervisorSession(backend);
      addTearDown(session.dispose);

      await tester.pumpWidget(_wrapScreen(session, size: const Size(390, 844)));
      await tester.pumpAndSettle();

      // Open Create milestone dialog and verify validation feedback.
      await _scrollTo(
        tester,
        find.byKey(const Key('supervisor_add_milestone_button')),
      );
      await tester.tap(
        find.byKey(const Key('supervisor_add_milestone_button')),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('supervisor_create_milestone_confirm')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Enter a milestone name.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('supervisor_milestone_name_field')),
        'Final Bench Demo',
      );
      await tester.tap(
        find.byKey(const Key('supervisor_create_milestone_confirm')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Choose a deadline date.'), findsOneWidget);

      await tester.tap(
        find.byKey(const Key('supervisor_milestone_deadline_picker')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('supervisor_create_milestone_confirm')),
      );
      await tester.pumpAndSettle();

      expect(backend.createMilestoneCount, 1);
      expect(backend.lastCreatedMilestoneName, 'Final Bench Demo');
      expect(find.text('Milestone created.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await _scrollTo(tester, find.text('Final Bench Demo'));
      expect(find.text('Final Bench Demo'), findsOneWidget);

      // Update deadline on existing milestone.
      await _scrollTo(
        tester,
        find.byKey(const Key('supervisor_edit_deadline_ms-srs')),
        delta: -180,
      );
      await tester.tap(
        find.byKey(const Key('supervisor_edit_deadline_ms-srs')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(backend.updateDeadlineCount, 1);
      expect(find.text('Deadline updated.'), findsOneWidget);
    },
  );

  testWidgets(
    'Supervisor can return a pending submission with feedback and inspect the saved feedback in history',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final backend = _SupervisorFakeBackend();
      final session = await _signedInSupervisorSession(backend);
      addTearDown(session.dispose);

      await tester.pumpWidget(_wrapScreen(session));
      await tester.pumpAndSettle();

      await _scrollTo(
        tester,
        find.byKey(const Key('pending_return_ver-srs-2')),
      );
      await tester.tap(find.byKey(const Key('pending_return_ver-srs-2')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('supervisor_return_feedback_field')),
        'Include oscilloscope waveform captures.',
      );
      await tester.tap(
        find.byKey(const Key('supervisor_confirm_return_button')),
      );
      await tester.pumpAndSettle();

      expect(backend.reviewPostCount, 1);
      expect(backend.lastReviewDecision, 'returned');
      expect(
        backend.lastReviewFeedback,
        'Include oscilloscope waveform captures.',
      );
      expect(find.text('Submission returned.'), findsOneWidget);
      expect(find.text('Review queue clear'), findsOneWidget);

      await _scrollTo(
        tester,
        find.byKey(const Key('supervisor_milestone_submissions_ms-srs')),
        delta: -220,
      );
      await tester.tap(
        find.byKey(const Key('supervisor_milestone_submissions_ms-srs')),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Include oscilloscope waveform captures.'),
        findsOneWidget,
      );
      expect(
        find.text('Add the E-stop wiring diagram and pin table.'),
        findsOneWidget,
      );
    },
  );
}
