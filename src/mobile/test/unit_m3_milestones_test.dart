import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gradtrack_mobile/core/config/app_config.dart';
import 'package:gradtrack_mobile/core/network/api_client.dart';
import 'package:gradtrack_mobile/core/storage/picked_file_helper.dart';
import 'package:gradtrack_mobile/core/storage/preferences_storage.dart';
import 'package:gradtrack_mobile/core/storage/token_storage.dart';
import 'package:gradtrack_mobile/core/theme/gt_theme.dart';
import 'package:gradtrack_mobile/state/session_controller.dart';
import 'package:gradtrack_mobile/state/workspace_controller.dart';
import 'package:gradtrack_mobile/ui/screens/home_screen.dart';
import 'package:gradtrack_mobile/ui/screens/milestone_detail_screen.dart';
import 'package:gradtrack_mobile/ui/screens/project_milestones_screen.dart';
import 'package:gradtrack_mobile/ui/screens/submission_sent_screen.dart';
import 'package:gradtrack_mobile/ui/screens/task_detail_sheet.dart';
import 'package:gradtrack_mobile/ui/widgets/gt_illustrations.dart';
import 'package:gradtrack_mobile/ui/widgets/gt_progress_ring.dart';
import 'package:gradtrack_mobile/ui/widgets/gt_stage_track.dart';
import 'package:gradtrack_mobile/ui/widgets/gt_states.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _MilestonesFakeBackend {
  int fileSubmitCount = 0;
  int linkRevisionCount = 0;
  int downloadCount = 0;
  bool failDownload = false;
  Completer<void>? downloadGate;
  String? lastSubmittedFilename;

  final List<Map<String, dynamic>> milestones = [
    {
      'id': 'ms-returned',
      'team_id': 'team-1',
      'name': 'UI Wireframes',
      'description': 'Deliver core student & supervisor mobile flows.',
      'due_at': DateTime.now()
          .toUtc()
          .subtract(const Duration(days: 1))
          .toIso8601String(),
      'created_by': 'u-sup',
      'created_at': '2026-11-20T10:00:00Z',
      'updated_at': '2026-11-20T10:00:00Z',
      'deadline_status': 'overdue',
    },
    {
      'id': 'ms-open',
      'team_id': 'team-1',
      'name': 'Hardware Integration',
      'description': 'Complete ESP32 + INA219 bench verification.',
      'due_at': DateTime.now()
          .toUtc()
          .add(const Duration(days: 6))
          .toIso8601String(),
      'created_by': 'u-sup',
      'created_at': '2026-11-25T10:00:00Z',
      'updated_at': '2026-11-25T10:00:00Z',
      'deadline_status': 'upcoming',
    },
    {
      'id': 'ms-approved',
      'team_id': 'team-1',
      'name': 'Project Proposal',
      'description': 'Approved graduation project scope.',
      'due_at': '2026-10-15T23:59:00Z',
      'created_by': 'u-sup',
      'created_at': '2026-10-01T10:00:00Z',
      'updated_at': '2026-10-01T10:00:00Z',
      'deadline_status': 'upcoming',
    },
  ];

  final Map<String, List<Map<String, dynamic>>> submissions = {
    'ms-returned': [
      {
        'id': 'ver-ret-1',
        'submission_id': 'sub-ret',
        'milestone_id': 'ms-returned',
        'team_id': 'team-1',
        'version_number': 1,
        'submitted_by': 'u-leader',
        'submitted_at': '2026-12-02T14:00:00Z',
        'deadline_at_submission': '2026-12-01T23:59:00Z',
        'is_late': true,
        'source_type': 'file',
        'original_filename': 'wireframes_v1.txt',
        'file_size_bytes': 128,
        'media_type': 'text/plain',
        'url': null,
        'review_status': 'returned',
      },
    ],
    'ms-open': [],
    'ms-approved': [
      {
        'id': 'ver-app-1',
        'submission_id': 'sub-app',
        'milestone_id': 'ms-approved',
        'team_id': 'team-1',
        'version_number': 1,
        'submitted_by': 'u-leader',
        'submitted_at': '2026-10-14T12:00:00Z',
        'deadline_at_submission': '2026-10-15T23:59:00Z',
        'is_late': false,
        'source_type': 'file',
        'original_filename': 'proposal_final.txt',
        'file_size_bytes': 64,
        'media_type': 'text/plain',
        'url': null,
        'review_status': 'approved',
      },
    ],
  };

  final Map<String, Map<String, dynamic>> reviews = {
    'ver-ret-1': {
      'id': 'rev-1',
      'submission_id': 'sub-ret',
      'version_id': 'ver-ret-1',
      'reviewer_id': 'u-sup',
      'decision': 'returned',
      'feedback': 'Add empty states for sensor offline screens.',
      'reviewed_at': '2026-12-03T09:00:00Z',
    },
    'ver-app-1': {
      'id': 'rev-2',
      'submission_id': 'sub-app',
      'version_id': 'ver-app-1',
      'reviewer_id': 'u-sup',
      'decision': 'approved',
      'feedback': 'Well-scoped proposal.',
      'reviewed_at': '2026-10-16T10:00:00Z',
    },
  };

  final List<Map<String, dynamic>> tasks = [
    {
      'id': 'task-ms-1',
      'team_id': 'team-1',
      'title': 'Capture offline state screens',
      'description': 'Document offline state in wireframes.',
      'status': 'in_progress',
      'priority': 'high',
      'created_by': 'u-leader',
      'assignee_id': 'u-leader',
      'updated_by': 'u-leader',
      'completed_by': null,
      'due_at': '2026-12-05T18:00:00Z',
      'estimated_minutes': 30,
      'milestone_id': 'ms-returned',
      'parent_task_id': null,
      'completed_at': null,
      'created_at': '2026-12-01T10:00:00Z',
      'updated_at': '2026-12-01T10:00:00Z',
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
              'total': tasks.length,
              'todo': 0,
              'in_progress': tasks.length,
              'done': 0,
              'overdue': 0,
            },
            'tasks_by_assignee': [],
            'milestones': {
              'total': milestones.length,
              'scheduled': milestones.length,
              'due_soon': 1,
              'overdue': 1,
              'not_submitted': 1,
              'pending_review': 0,
              'returned': 1,
              'approved': 1,
            },
            'late_submissions': 1,
            'upcoming': [],
          }),
          200,
        );
      }
      if (path == '/teams/team-1/milestones') {
        return http.Response(jsonEncode(milestones), 200);
      }
      if (path == '/teams/team-1/tasks') {
        return http.Response(jsonEncode(tasks), 200);
      }
      if (path == '/teams/team-1/tasks/task-ms-1') {
        return http.Response(
          jsonEncode({...tasks.first, 'checklist_items': []}),
          200,
        );
      }
      if (path.startsWith('/teams/team-1/tasks/task-ms-1/')) {
        return http.Response(jsonEncode([]), 200);
      }
      if (path == '/teams/team-1/calendar') {
        return http.Response(jsonEncode([]), 200);
      }
      if (path == '/notifications') {
        return http.Response(jsonEncode([]), 200);
      }
      if (path == '/focus-sessions') {
        return http.Response(jsonEncode([]), 200);
      }

      final subsMatch = RegExp(
        r'^/teams/team-1/milestones/([^/]+)/submissions$',
      ).firstMatch(path);
      if (subsMatch != null && request.method == 'GET') {
        final msId = subsMatch.group(1)!;
        return http.Response(jsonEncode(submissions[msId] ?? []), 200);
      }

      if (path == '/teams/team-1/milestones/ms-open/submissions/file' &&
          request.method == 'POST') {
        fileSubmitCount++;
        final bodyText = latin1.decode(request.bodyBytes);
        final match = RegExp(r'filename="([^"]+)"').firstMatch(bodyText);
        lastSubmittedFilename = match?.group(1) ?? 'upload.txt';
        final created = {
          'id': 'ver-open-1',
          'submission_id': 'sub-open',
          'milestone_id': 'ms-open',
          'team_id': 'team-1',
          'version_number': 1,
          'submitted_by': 'u-leader',
          'submitted_at': '2026-12-06T12:00:00Z',
          'deadline_at_submission': '2026-12-12T23:59:00Z',
          'is_late': false,
          'source_type': 'file',
          'original_filename': lastSubmittedFilename,
          'file_size_bytes': 14,
          'media_type': 'text/plain',
          'url': null,
          'review_status': 'pending_review',
        };
        submissions['ms-open'] = [created];
        return http.Response(jsonEncode(created), 201);
      }

      if (path ==
              '/teams/team-1/milestones/ms-returned/submissions/revisions/link' &&
          request.method == 'POST') {
        linkRevisionCount++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final created = {
          'id': 'ver-ret-2',
          'submission_id': 'sub-ret',
          'milestone_id': 'ms-returned',
          'team_id': 'team-1',
          'version_number': 2,
          'submitted_by': 'u-leader',
          'submitted_at': '2026-12-06T12:05:00Z',
          'deadline_at_submission': '2026-12-05T23:59:00Z',
          'is_late': true,
          'source_type': 'link',
          'original_filename': null,
          'file_size_bytes': null,
          'media_type': null,
          'url': body['url'],
          'review_status': 'pending_review',
        };
        submissions['ms-returned'] = [...submissions['ms-returned']!, created];
        return http.Response(jsonEncode(created), 201);
      }

      final reviewMatch = RegExp(
        r'^/teams/team-1/milestones/[^/]+/submissions/([^/]+)/review$',
      ).firstMatch(path);
      if (reviewMatch != null && request.method == 'GET') {
        final rev = reviews[reviewMatch.group(1)!];
        if (rev == null) return http.Response('{"detail":"Not found"}', 404);
        return http.Response(jsonEncode(rev), 200);
      }

      final dlMatch = RegExp(
        r'^/teams/team-1/milestones/([^/]+)/submissions/([^/]+)/download$',
      ).firstMatch(path);
      if (dlMatch != null && request.method == 'GET') {
        downloadCount++;
        if (downloadGate != null) await downloadGate!.future;
        if (failDownload) {
          return http.Response(
            jsonEncode({'detail': 'Submission file is unavailable'}),
            503,
          );
        }
        final vId = dlMatch.group(2)!;
        if (vId == 'ver-app-1') {
          return http.Response.bytes(
            utf8.encode('Approved proposal text'),
            200,
          );
        }
        return http.Response.bytes(
          utf8.encode('Wireframes v1 private notes'),
          200,
        );
      }

      return http.Response('{"detail":"Not found"}', 404);
    });
  }
}

SessionController _buildSession(_MilestonesFakeBackend backend) {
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

  group('Phase M3 Group 2 — ProjectMilestones & MilestoneDetail', () {
    testWidgets(
      'ProjectMilestonesScreen supports search, status filters, clear CTA, Late badges, and detail navigation',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final backend = _MilestonesFakeBackend();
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
              home: Scaffold(
                body: ProjectMilestonesScreen(
                  session: session,
                  workspace: workspace,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Team Helios'), findsOneWidget);
        expect(
          find.textContaining('1 of 3 milestones approved'),
          findsOneWidget,
        );
        expect(find.text('UI Wireframes'), findsOneWidget);
        expect(find.text('Hardware Integration'), findsOneWidget);
        expect(find.text('Project Proposal'), findsOneWidget);
        expect(find.text('LATE'), findsOneWidget);
        expect(
          tester.getTopLeft(find.byKey(const Key('milestone_filter_all'))).dy,
          closeTo(
            tester
                .getTopLeft(find.byKey(const Key('milestone_filter_approved')))
                .dy,
            1.0,
          ),
        );

        // Filter to Approved only.
        await tester.ensureVisible(
          find.byKey(const Key('milestone_filter_approved')),
        );
        await tester.tap(find.byKey(const Key('milestone_filter_approved')));
        await tester.pumpAndSettle();
        expect(find.text('Project Proposal'), findsOneWidget);
        expect(find.text('UI Wireframes'), findsNothing);

        // Search mismatch shows Clear filters CTA and resets cleanly.
        await tester.tap(find.byKey(const Key('milestones_search_toggle')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('milestones_search_field')),
          'does_not_exist',
        );
        await tester.pumpAndSettle();
        expect(find.text('No matching milestones'), findsOneWidget);
        await tester.tap(find.text('Clear filters'));
        await tester.pumpAndSettle();
        expect(find.text('UI Wireframes'), findsOneWidget);

        // Tap milestone tile opens MilestoneDetailScreen.
        await tester.tap(find.text('UI Wireframes'));
        await tester.pumpAndSettle();
        expect(find.byType(MilestoneDetailScreen), findsOneWidget);
      },
    );

    testWidgets(
      'MilestoneDetailScreen links tasks, validates bounded file uploads with Android cache cleanup, submits link revisions, and downloads private submission files safely',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final tempDir = Directory.systemTemp.createTempSync('gt_m3_ms_test_');
        addTearDown(() => tempDir.deleteSync(recursive: true));
        File? stagedFile;
        File stageCached(String ts, String name, List<int> bytes) {
          final dir = Directory('${tempDir.path}/cache/file_picker/$ts')
            ..createSync(recursive: true);
          return File('${dir.path}/$name')..writeAsBytesSync(bytes);
        }

        var pickerMode = 'oversize';
        var seenWithData = true;
        var seenWithReadStream = false;
        PickedFileHelper.debugPickFilesOverride =
            ({
              required allowedExtensions,
              required withData,
              required withReadStream,
            }) async {
              seenWithData = withData;
              seenWithReadStream = withReadStream;
              if (pickerMode == 'invalid') {
                stagedFile = stageCached('1733489000201', 'bad.exe', const [
                  1,
                  2,
                ]);
                return FilePickerResult([
                  PlatformFile(
                    name: 'bad.exe',
                    path: stagedFile!.path,
                    size: 2,
                    identifier: 'content://com.android.providers.media/201',
                  ),
                ]);
              }
              if (pickerMode == 'oversize') {
                stagedFile = stageCached('1733489000202', 'big.pdf', const [
                  1,
                  2,
                ]);
                return FilePickerResult([
                  PlatformFile(
                    name: 'big.pdf',
                    path: stagedFile!.path,
                    size: PickedFileHelper.maxUploadBytes + 1,
                    identifier: 'content://com.android.providers.media/202',
                  ),
                ]);
              }
              final bytes = utf8.encode('hardware ok v1');
              stagedFile = stageCached(
                '1733489000203',
                'bench_report.txt',
                bytes,
              );
              return FilePickerResult([
                PlatformFile(
                  name: 'bench_report.txt',
                  path: stagedFile!.path,
                  size: bytes.length,
                  readStream: Stream<List<int>>.fromIterable([bytes]),
                  identifier: 'content://com.android.providers.media/203',
                ),
              ]);
            };
        addTearDown(() => PickedFileHelper.debugPickFilesOverride = null);

        final backend = _MilestonesFakeBackend();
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

        // 1. Returned milestone: linked task + private file download duplicate guard + link revision.
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(412, 915),
              disableAnimations: true,
            ),
            child: MaterialApp(
              theme: GtTheme.light(),
              home: MilestoneDetailScreen(
                key: const ValueKey('ms-approved'),
                session: session,
                workspace: workspace,
                milestoneId: 'ms-returned',
                testPlatformOverride: TargetPlatform.android,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('LINKED TASKS (1)'), findsOneWidget);
        await tester.ensureVisible(
          find.byKey(const Key('milestone_linked_task_task-ms-1')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('milestone_linked_task_task-ms-1')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(TaskDetailSheet), findsOneWidget);
        Navigator.of(tester.element(find.byType(TaskDetailSheet))).pop();
        await tester.pumpAndSettle();

        // Download version file with in-flight duplicate guard.
        backend.downloadGate = Completer<void>();
        await tester.ensureVisible(
          find.byKey(const Key('submission_download_ver-ret-1')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('submission_download_ver-ret-1')),
        );
        await tester.pump();
        await tester.tap(
          find.byKey(const Key('submission_download_ver-ret-1')),
        );
        await tester.pump();
        expect(backend.downloadCount, 1);
        backend.downloadGate!.complete();
        backend.downloadGate = null;
        await tester.pumpAndSettle();
        expect(find.text('Wireframes v1 private notes'), findsOneWidget);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        // Download error shows inline banner cleanly.
        backend.failDownload = true;
        await tester.tap(
          find.byKey(const Key('submission_download_ver-ret-1')),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('unavailable'), findsOneWidget);
        backend.failDownload = false;

        // Invalid & valid HTTPS link revision -> opens SubmissionSentScreen.
        await tester.ensureVisible(find.text('HTTPS link'));
        await tester.tap(find.text('HTTPS link'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('submission_link_field')),
          'http://insecure.example/v2',
        );
        await tester.tap(find.byKey(const Key('submission_submit_button')));
        await tester.pumpAndSettle();
        expect(
          find.text('Enter a valid https:// submission URL.'),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const Key('submission_link_field')),
          'https://example.org/helios/wireframes-v2',
        );
        await tester.tap(find.byKey(const Key('submission_submit_button')));
        await tester.pumpAndSettle();
        expect(backend.linkRevisionCount, 1);
        expect(find.byType(SubmissionSentScreen), findsOneWidget);
        Navigator.of(tester.element(find.byType(SubmissionSentScreen))).pop();
        await tester.pumpAndSettle();

        // 2. Open milestone: bounded file upload (oversize, invalid, valid + cache cleanup).
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(412, 915),
              disableAnimations: true,
            ),
            child: MaterialApp(
              theme: GtTheme.light(),
              home: MilestoneDetailScreen(
                key: const ValueKey('ms-open'),
                session: session,
                workspace: workspace,
                milestoneId: 'ms-open',
                testPlatformOverride: TargetPlatform.android,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        pickerMode = 'oversize';
        await tester.tap(find.byKey(const Key('submission_pick_file_button')));
        await tester.pumpAndSettle();
        expect(
          find.text('File exceeds the 20 MiB backend limit.'),
          findsOneWidget,
        );
        expect(stagedFile!.existsSync(), isFalse);

        pickerMode = 'invalid';
        await tester.tap(find.byKey(const Key('submission_pick_file_button')));
        await tester.pumpAndSettle();
        expect(find.textContaining('Unsupported file type'), findsOneWidget);
        expect(stagedFile!.existsSync(), isFalse);

        pickerMode = 'valid';
        await tester.tap(find.byKey(const Key('submission_pick_file_button')));
        await tester.pumpAndSettle();
        expect(seenWithData, isFalse);
        expect(seenWithReadStream, isTrue);
        expect(stagedFile!.existsSync(), isFalse);
        expect(find.text('bench_report.txt'), findsOneWidget);

        await tester.tap(find.byKey(const Key('submission_submit_button')));
        await tester.pumpAndSettle();
        expect(backend.fileSubmitCount, 1);
        expect(backend.lastSubmittedFilename, 'bench_report.txt');
        expect(find.byType(SubmissionSentScreen), findsOneWidget);
        expect(find.text('Replay'), findsNothing);
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();

        // 3. Approved milestone view supports approved deliverable download & hides Replay under reduced motion.
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(412, 915),
              disableAnimations: true,
            ),
            child: MaterialApp(
              theme: GtTheme.light(),
              home: MilestoneDetailScreen(
                key: const ValueKey('ms-approved'),
                session: session,
                workspace: workspace,
                milestoneId: 'ms-approved',
                testPlatformOverride: TargetPlatform.android,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('MILESTONE APPROVED'), findsOneWidget);
        final seal = tester.widget<ApprovedSealStamp>(
          find.byType(ApprovedSealStamp),
        );
        expect(seal.label, 'GRADTRACK · APPROVED');
        expect(find.text('Start'), findsOneWidget);
        expect(find.textContaining('Stage'), findsOneWidget);
        expect(find.text('Finish'), findsOneWidget);
        expect(find.text('Replay'), findsNothing);
        await tester.ensureVisible(
          find.byKey(const Key('approved_submission_download_ver-app-1')),
        );
        await tester.tap(
          find.byKey(const Key('approved_submission_download_ver-app-1')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Approved proposal text'), findsOneWidget);
      },
    );

    testWidgets(
      'Home lifecycle track uses concise position labels without truncating milestone names',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final backend = _MilestonesFakeBackend();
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
              home: Scaffold(
                body: HomeScreen(
                  session: session,
                  workspace: workspace,
                  onOpenProjectTab: () {},
                  onOpenTasksTab: () {},
                  onOpenAddTask: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Start'), findsOneWidget);
        expect(find.text('Current'), findsOneWidget);
        expect(find.text('Finish'), findsOneWidget);
        expect(find.textContaining('…'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Empty milestones render single vector empty state on ProjectMilestonesScreen and clean empty card on HomeScreen',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final backend = _MilestonesFakeBackend();
        backend.milestones.clear();
        backend.tasks.clear();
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
              home: Scaffold(
                body: ProjectMilestonesScreen(
                  session: session,
                  workspace: workspace,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('MILESTONE PROGRESS'), findsNothing);
        expect(find.byType(GtEmptyState), findsOneWidget);
        expect(find.byType(GtEmptyIllustration), findsOneWidget);
        expect(find.text('No milestones yet'), findsOneWidget);
        final emptyCard = tester.getRect(
          find.byKey(const Key('gt_empty_state_card')),
        );
        final projectHeader = tester.getRect(
          find.byKey(const Key('project_header')),
        );
        final projectViewport = tester.getRect(
          find.byKey(const Key('project_empty_viewport')),
        );
        expect(emptyCard.width, greaterThan(300));
        expect(emptyCard.height, greaterThan(400));
        expect(emptyCard.top - projectHeader.bottom, lessThan(60));
        expect(
          projectViewport.bottom - emptyCard.bottom,
          inInclusiveRange(0, 60),
        );

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(412, 915),
              disableAnimations: true,
            ),
            child: MaterialApp(
              theme: GtTheme.light(),
              home: Scaffold(
                body: HomeScreen(
                  session: session,
                  workspace: workspace,
                  onOpenProjectTab: () {},
                  onOpenTasksTab: () {},
                  onOpenAddTask: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('ACTIVE WORKSPACE'), findsOneWidget);
        expect(find.text('Ready for your first milestone'), findsOneWidget);
        expect(find.text('Milestones appear along this track'), findsOneWidget);
        expect(find.text('No milestones yet'), findsOneWidget);
        expect(find.text('Open Project'), findsOneWidget);
      },
    );

    testWidgets(
      'ProjectMilestonesScreen orders milestones chronologically with hero motif and renders without overflow at 360x800 and 412x915',
      (tester) async {
        final backend = _MilestonesFakeBackend();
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
                  body: ProjectMilestonesScreen(
                    session: session,
                    workspace: workspace,
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 950));
          expect(tester.takeException(), isNull);

          expect(find.byType(GtCanvasBackdrop), findsOneWidget);
          expect(find.text('PROJECT'), findsOneWidget);

          expect(find.byType(GtScreenTrackBackdrop), findsOneWidget);
          expect(find.byType(GtFeatureCard), findsOneWidget);
          expect(find.byType(GtProgressRing), findsOneWidget);
          expect(find.byType(GtStageTrack), findsOneWidget);
          expect(find.text('Supervisor assigned'), findsOneWidget);
          expect(find.text('1 member'), findsOneWidget);

          // Chronological ordering: Project Proposal -> UI Wireframes -> Hardware Integration.
          final proposalTop = tester
              .getTopLeft(find.text('Project Proposal'))
              .dy;
          final wireframesTop = tester
              .getTopLeft(find.text('UI Wireframes'))
              .dy;
          final hardwareTop = tester
              .getTopLeft(find.text('Hardware Integration'))
              .dy;
          expect(proposalTop, lessThan(wireframesTop));
          expect(wireframesTop, lessThan(hardwareTop));
          expect(
            tester.getTopLeft(find.byKey(const Key('milestone_filter_all'))).dy,
            closeTo(
              tester
                  .getTopLeft(
                    find.byKey(const Key('milestone_filter_approved')),
                  )
                  .dy,
              1.0,
            ),
          );

          // Filter shows explicit step badge for retained ordering context.
          await tester.ensureVisible(
            find.byKey(const Key('milestone_filter_returned')),
          );
          await tester.tap(find.byKey(const Key('milestone_filter_returned')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 260));
          expect(tester.takeException(), isNull);
          expect(find.text('Step 2'), findsOneWidget);

          await tester.ensureVisible(
            find.byKey(const Key('milestone_filter_all')),
          );
          await tester.tap(find.byKey(const Key('milestone_filter_all')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 260));
        }

        tester.view.reset();
      },
    );
  });
}
