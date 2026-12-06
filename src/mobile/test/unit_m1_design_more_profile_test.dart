import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gradtrack_mobile/app.dart';
import 'package:gradtrack_mobile/core/config/app_config.dart';
import 'package:gradtrack_mobile/core/network/api_client.dart';
import 'package:gradtrack_mobile/core/storage/preferences_storage.dart';
import 'package:gradtrack_mobile/core/storage/token_storage.dart';
import 'package:gradtrack_mobile/core/theme/gt_colors.dart';
import 'package:gradtrack_mobile/core/theme/gt_theme.dart';
import 'package:gradtrack_mobile/data/models/task_models.dart';
import 'package:gradtrack_mobile/state/session_controller.dart';
import 'package:gradtrack_mobile/state/workspace_controller.dart';
import 'package:gradtrack_mobile/ui/screens/auth_screen.dart';
import 'package:gradtrack_mobile/ui/screens/focus_screen.dart';
import 'package:gradtrack_mobile/ui/screens/milestone_detail_screen.dart';
import 'package:gradtrack_mobile/ui/screens/notifications_screen.dart';
import 'package:gradtrack_mobile/ui/screens/profile_detail_screen.dart';
import 'package:gradtrack_mobile/ui/screens/project_milestones_screen.dart';
import 'package:gradtrack_mobile/ui/widgets/gt_animations.dart';
import 'package:gradtrack_mobile/ui/widgets/gt_illustrations.dart';
import 'package:gradtrack_mobile/ui/widgets/gt_logo.dart';
import 'package:gradtrack_mobile/ui/widgets/gt_states.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _M1FakeBackend {
  _M1FakeBackend({this.isLeader = false, this.hasAvatar = false});

  final bool isLeader;
  bool hasAvatar;
  Map<String, dynamic>? lastProfilePatch;

  Completer<void>? avatarUploadGate;
  Completer<void>? avatarDeleteGate;
  int avatarUploadCount = 0;
  int avatarDeleteCount = 0;
  int avatarUploadStatus = 200;
  String avatarUploadErrorBody = '{"detail":"Unsupported image format."}';
  int avatarDeleteStatus = 204;
  String avatarDeleteErrorBody = '{"detail":"Could not remove avatar."}';

  String displayName = 'Mariam Adel';
  String? studentNumber = '20220417';
  String? faculty = 'Engineering';
  String? department = 'Computer & Communications';
  String? academicLevel = 'Level 4';
  String? bio = 'Embedded & Flutter track.';

  http.Client createClient() {
    return MockClient((request) async {
      final path = request.url.path;

      if (path == '/auth/login') {
        return http.Response(
          jsonEncode({
            'access_token': 'tok-m1',
            'token_type': 'Bearer',
            'expires_in': 900,
          }),
          200,
        );
      }

      if (path == '/auth/me' && request.method == 'GET') {
        return http.Response(_userJson(), 200);
      }

      if (path == '/auth/me/avatar' && request.method == 'GET') {
        if (!hasAvatar) {
          return http.Response('{"detail":"Avatar not found"}', 404);
        }
        // Minimal 1x1 transparent PNG bytes.
        return http.Response.bytes(
          const [
            137,
            80,
            78,
            71,
            13,
            10,
            26,
            10,
            0,
            0,
            0,
            13,
            73,
            72,
            68,
            82,
            0,
            0,
            0,
            1,
            0,
            0,
            0,
            1,
            8,
            6,
            0,
            0,
            0,
            31,
            21,
            196,
            137,
            0,
            0,
            0,
            11,
            73,
            68,
            65,
            84,
            120,
            156,
            99,
            96,
            0,
            2,
            0,
            0,
            5,
            0,
            1,
            13,
            10,
            45,
            180,
            0,
            0,
            0,
            0,
            73,
            69,
            78,
            68,
            174,
            66,
            96,
            130,
          ],
          200,
          headers: {'content-type': 'image/png'},
        );
      }

      if (path == '/auth/me/avatar' && request.method == 'POST') {
        avatarUploadCount++;
        if (avatarUploadGate != null && !avatarUploadGate!.isCompleted) {
          await avatarUploadGate!.future;
        }
        if (avatarUploadStatus >= 400) {
          return http.Response(avatarUploadErrorBody, avatarUploadStatus);
        }
        hasAvatar = true;
        return http.Response(_userJson(), 200);
      }

      if (path == '/auth/me/avatar' && request.method == 'DELETE') {
        avatarDeleteCount++;
        if (avatarDeleteGate != null && !avatarDeleteGate!.isCompleted) {
          await avatarDeleteGate!.future;
        }
        if (avatarDeleteStatus >= 400) {
          return http.Response(avatarDeleteErrorBody, avatarDeleteStatus);
        }
        hasAvatar = false;
        return http.Response('', 204);
      }

      if (path == '/auth/me' && request.method == 'PATCH') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        lastProfilePatch = body;
        if (body.containsKey('display_name')) {
          displayName = body['display_name'] as String;
        }
        if (body.containsKey('student_number')) {
          studentNumber = body['student_number'] as String?;
        }
        if (body.containsKey('faculty')) {
          faculty = body['faculty'] as String?;
        }
        if (body.containsKey('department')) {
          department = body['department'] as String?;
        }
        if (body.containsKey('academic_level')) {
          academicLevel = body['academic_level'] as String?;
        }
        if (body.containsKey('bio')) {
          bio = body['bio'] as String?;
        }
        return http.Response(_userJson(), 200);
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
                  'display_name': displayName,
                  'role': isLeader ? 'leader' : 'member',
                  'has_avatar': false,
                },
                {
                  'user_id': 'u-nour',
                  'display_name': 'Nour El-Sayed',
                  'role': isLeader ? 'member' : 'leader',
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
              'scheduled': 0,
              'due_soon': 1,
              'overdue': 0,
              'not_submitted': 0,
              'pending_review': 0,
              'returned': 1,
              'approved': 0,
            },
            'late_submissions': 1,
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
              'name': 'UI wireframes',
              'description': 'Mobile flows',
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
              'id': 'ver-1',
              'submission_id': 'sub-1',
              'milestone_id': 'ms-1',
              'team_id': 'team-1',
              'version_number': 1,
              'submitted_by': 'u-mariam',
              'submitted_at': '2026-12-03T12:00:00Z',
              'deadline_at_submission': '2026-12-20T23:59:00Z',
              'is_late': true,
              'source_type': 'link',
              'original_filename': null,
              'file_size_bytes': null,
              'media_type': null,
              'url': 'https://example.org/v1',
              'review_status': 'returned',
            },
          ]),
          200,
        );
      }

      if (path == '/teams/team-1/milestones/ms-1/submissions/ver-1/review') {
        return http.Response(
          jsonEncode({
            'id': 'rev-1',
            'version_id': 'ver-1',
            'reviewer_id': 'u-sup',
            'decision': 'returned',
            'feedback': 'Polish More & Profile spacing.',
            'reviewed_at': '2026-12-04T15:00:00Z',
          }),
          200,
        );
      }

      if (path == '/teams/team-1/tasks') {
        return http.Response(
          jsonEncode([
            {
              'id': 'task-1',
              'team_id': 'team-1',
              'title': 'Align More navigation grid',
              'description': null,
              'status': 'todo',
              'priority': 'high',
              'created_by': 'u-nour',
              'assignee_id': 'u-mariam',
              'updated_by': 'u-nour',
              'completed_by': null,
              'due_at': '2026-12-10T23:59:00Z',
              'estimated_minutes': 45,
              'milestone_id': 'ms-1',
              'parent_task_id': null,
              'completed_at': null,
              'created_at': '2026-12-01T10:00:00Z',
              'updated_at': '2026-12-01T10:00:00Z',
            },
          ]),
          200,
        );
      }

      if (path == '/teams/team-1/calendar') {
        return http.Response('[]', 200);
      }

      if (path == '/notifications') {
        return http.Response(
          jsonEncode([
            {
              'id': 'rem-1',
              'kind': 'milestone_due_soon',
              'source_id': 'ms-1',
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

      if (path == '/focus-sessions') {
        return http.Response('[]', 200);
      }

      return http.Response('{"detail":"Not found"}', 404);
    });
  }

  String _userJson() {
    return jsonEncode({
      'id': 'u-mariam',
      'email': 'mariam.adel@university.edu',
      'display_name': displayName,
      'system_role': 'student',
      'student_number': studentNumber,
      'faculty': faculty,
      'department': department,
      'academic_level': academicLevel,
      'bio': bio,
      'has_avatar': hasAvatar,
    });
  }
}

SessionController _buildSession(
  _M1FakeBackend backend, {
  MemoryTokenStorage? tokenStorage,
}) {
  late SessionController session;
  final client = ApiClient(
    baseUrl: 'http://127.0.0.1:8000',
    httpClient: backend.createClient(),
    onUnauthorized: () => session.handleUnauthorized(),
  );
  session = SessionController(
    initialConfig: const AppConfig(apiBaseUrl: 'http://127.0.0.1:8000'),
    tokenStorage: tokenStorage ?? MemoryTokenStorage(),
    preferencesStorage: MemoryPreferencesStorage(onboardingCompleted: true),
    apiClient: client,
  );
  return session;
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('Unit M1 design primitives & reduced motion', () {
    testWidgets(
      'GtRingSpinner, GtRiseIn, and GtSkeletonBox settle immediately when disableAnimations or accessibleNavigation is true',
      (tester) async {
        for (final mq in const [
          MediaQueryData(disableAnimations: true),
          MediaQueryData(accessibleNavigation: true),
        ]) {
          await tester.pumpWidget(
            MediaQuery(
              data: mq,
              child: MaterialApp(
                theme: GtTheme.light(),
                home: const Scaffold(
                  body: Column(
                    children: [
                      GtRingSpinner(color: GtColors.burgundy),
                      GtRiseIn(
                        delay: Duration(milliseconds: 250),
                        child: Text('Immediate content'),
                      ),
                      GtSkeletonBox(width: 120, height: 16),
                      GtSkeletonCard(lines: 2),
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Immediate content'), findsOneWidget);
        }
      },
    );

    testWidgets(
      'GtPriorityBars, GtLateBadge, GtStatusChip, and GtFeatureCard render canonical indicators',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: GtTheme.light(),
            home: Scaffold(
              body: Column(
                children: [
                  GtFeatureCard(
                    child: Text(
                      'Hero feature',
                      style: GtTheme.display(
                        size: 20,
                        color: GtColors.surfaceWhite,
                      ),
                    ),
                  ),
                  GtPriorityBars.fromTaskPriority(TaskPriority.low),
                  GtPriorityBars.fromTaskPriority(TaskPriority.medium),
                  GtPriorityBars.fromTaskPriority(TaskPriority.high),
                  const GtLateBadge(),
                  const GtStatusChip(
                    label: 'Approved',
                    foreground: GtColors.statusNavy,
                    background: GtColors.statusBlueBg,
                    icon: Icons.verified_outlined,
                  ),
                ],
              ),
            ),
          ),
        );

        expect(find.text('Hero feature'), findsOneWidget);
        expect(find.text('Low'), findsOneWidget);
        expect(find.text('Medium'), findsOneWidget);
        expect(find.text('High'), findsOneWidget);
        expect(find.text('LATE'), findsOneWidget);
        expect(find.text('Approved'), findsOneWidget);
        expect(find.byIcon(Icons.verified_outlined), findsOneWidget);
      },
    );

    test('ProfileDetailScreen.maskStudentNumber masks safely', () {
      expect(ProfileDetailScreen.maskStudentNumber('20220417'), '••••0417');
      expect(ProfileDetailScreen.maskStudentNumber('0417'), '••••');
      expect(ProfileDetailScreen.maskStudentNumber('   '), 'Not set');
    });
  });

  group('Unit M1 More hub, Profile reveal & Sign-out confirmation', () {
    testWidgets(
      'More renders 3-column quick-action hub with working destinations (Team, Milestones, Submissions, Focus, Notifications, Profile)',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final backend = _M1FakeBackend(isLeader: true);
        final session = _buildSession(backend);
        await session.signIn(
          email: 'mariam.adel@university.edu',
          password: 'valid_long_passphrase_2026',
        );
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

        // Five primary tabs remain intact; More uses the 2x2 grid icon.
        expect(find.byIcon(Icons.grid_view_outlined), findsOneWidget);
        await tester.tap(find.byIcon(Icons.grid_view_outlined));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('more_profile_summary_card')),
          findsOneWidget,
        );
        expect(find.text('Team Lead · Team Helios'), findsOneWidget);
        expect(find.byKey(const Key('more_tile_team')), findsOneWidget);
        expect(find.byKey(const Key('more_tile_milestones')), findsOneWidget);
        expect(find.byKey(const Key('more_tile_submissions')), findsOneWidget);
        expect(find.byKey(const Key('more_tile_focus')), findsOneWidget);
        expect(
          find.byKey(const Key('more_tile_notifications')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('more_tile_profile')), findsOneWidget);

        // 1. Team tile opens Team sheet with roster and leader-only Add button.
        await tester.tap(find.byKey(const Key('more_tile_team')));
        await tester.pumpAndSettle();
        expect(find.text('Team · Team Helios'), findsOneWidget);
        expect(find.text('Nour El-Sayed'), findsOneWidget);
        expect(
          find.byKey(const Key('team_sheet_add_member_button')),
          findsOneWidget,
        );
        Navigator.of(tester.element(find.text('Team · Team Helios'))).pop();
        await tester.pumpAndSettle();

        // 2. Submissions tile opens Submissions overview -> MilestoneDetailScreen.
        await tester.tap(find.byKey(const Key('more_tile_submissions')));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Select a milestone to inspect versions, feedback, or upload.',
          ),
          findsOneWidget,
        );
        expect(find.text('LATE'), findsOneWidget);
        await tester.tap(find.text('UI wireframes').last);
        await tester.pumpAndSettle();
        expect(find.byType(MilestoneDetailScreen), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();

        // 3. Focus tile opens FocusScreen.
        await tester.tap(find.byKey(const Key('more_tile_focus')));
        await tester.pumpAndSettle();
        expect(find.byType(FocusScreen), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();

        // 4. Notifications tile opens NotificationsScreen.
        await tester.tap(find.byKey(const Key('more_tile_notifications')));
        await tester.pumpAndSettle();
        expect(find.byType(NotificationsScreen), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();

        // 5. Milestones tile switches to Project tab.
        await tester.tap(find.byKey(const Key('more_tile_milestones')));
        await tester.pumpAndSettle();
        expect(find.byType(ProjectMilestonesScreen), findsOneWidget);
      },
    );

    testWidgets(
      'ProfileDetailScreen masks student ID by default, reveals/hides explicitly, and persists edits',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final backend = _M1FakeBackend(isLeader: false);
        final session = _buildSession(backend);
        await session.signIn(
          email: 'mariam.adel@university.edu',
          password: 'valid_long_passphrase_2026',
        );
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

        await tester.tap(find.byIcon(Icons.grid_view_outlined));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('more_tile_profile')));
        await tester.pumpAndSettle();

        expect(find.byType(ProfileDetailScreen), findsOneWidget);
        expect(find.text('Mariam Adel'), findsOneWidget);
        expect(find.text('Engineering'), findsOneWidget);
        expect(find.text('Computer & Communications'), findsOneWidget);
        expect(find.text('Level 4'), findsOneWidget);
        expect(find.text('mariam.adel@university.edu'), findsOneWidget);
        expect(find.text('2 members · Supervisor assigned'), findsOneWidget);

        // Masked by default; full number is not shown.
        expect(find.text('••••0417'), findsOneWidget);
        expect(find.text('20220417'), findsNothing);

        // Reveal student ID.
        await tester.tap(
          find.byKey(const Key('profile_reveal_student_id_button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('20220417'), findsOneWidget);
        expect(find.text('••••0417'), findsNothing);

        // Hide student ID again.
        await tester.tap(
          find.byKey(const Key('profile_reveal_student_id_button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('••••0417'), findsOneWidget);
        expect(find.text('20220417'), findsNothing);

        // Edit profile updates existing backend fields only.
        await tester.tap(find.byKey(const Key('profile_edit_button')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Faculty'),
          'Computer Science',
        );
        await tester.ensureVisible(find.text('Save changes'));
        await tester.tap(find.text('Save changes'));
        await tester.pumpAndSettle();

        expect(backend.lastProfilePatch?['faculty'], 'Computer Science');
        expect(find.text('Computer Science'), findsOneWidget);
      },
    );

    testWidgets(
      'Sign-out confirmation cancels without clearing workspace and confirms cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final backend = _M1FakeBackend(isLeader: false);
        final tokenStorage = MemoryTokenStorage();
        final session = _buildSession(backend, tokenStorage: tokenStorage);
        await session.signIn(
          email: 'mariam.adel@university.edu',
          password: 'valid_long_passphrase_2026',
        );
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

        expect(workspace.progress, isNotNull);
        expect(workspace.tasks, isNotEmpty);

        await tester.tap(find.byIcon(Icons.grid_view_outlined));
        await tester.pumpAndSettle();

        // Tap Sign out -> Cancel keeps session & workspace intact.
        await tester.ensureVisible(find.byKey(const Key('more_sign_out_tile')));
        await tester.tap(find.byKey(const Key('more_sign_out_tile')));
        await tester.pumpAndSettle();
        expect(find.text('Sign out of GradTrack?'), findsOneWidget);

        await tester.tap(find.byKey(const Key('sign_out_cancel_button')));
        await tester.pumpAndSettle();
        expect(session.isAuthenticated, isTrue);
        expect(workspace.progress, isNotNull);
        expect(workspace.tasks, isNotEmpty);

        // Tap Sign out -> Confirm clears session, token, and workspace -> AuthScreen.
        await tester.tap(find.byKey(const Key('more_sign_out_tile')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('sign_out_confirm_button')));
        await tester.pumpAndSettle();

        expect(session.isAuthenticated, isFalse);
        expect(session.currentUser, isNull);
        expect(session.phase, SessionPhase.unauthenticated);
        expect(await tokenStorage.readToken(), isNull);
        expect(workspace.progress, isNull);
        expect(workspace.milestones, isEmpty);
        expect(workspace.tasks, isEmpty);
        expect(workspace.reminders, isEmpty);
        expect(workspace.focusSessions, isEmpty);
        expect(find.byType(AuthScreen), findsOneWidget);
      },
    );
  });

  group('Unit M1 Profile avatar guards & failure handling', () {
    const filePickerChannel = MethodChannel(
      'miguelruivo.flutter.plugins.filepicker',
    );

    testWidgets(
      'ProfileDetailScreen handles picker failure & cancellation safely and restores controls',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        var mode = 'cancel';
        messenger.setMockMethodCallHandler(filePickerChannel, (call) async {
          if (mode == 'throw') {
            throw PlatformException(
              code: 'picker_error',
              message: 'synthetic-picker-error-detail',
            );
          }
          if (mode == 'cancel') {
            return null;
          }
          if (mode == 'oversize') {
            return [
              <String, dynamic>{
                'name': 'large.png',
                'path': '/tmp/large.png',
                'size': 2 * 1024 * 1024 + 1,
                'bytes': Uint8List(2 * 1024 * 1024 + 1),
              },
            ];
          }
          return null;
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(filePickerChannel, null),
        );

        final backend = _M1FakeBackend(hasAvatar: true);
        final session = _buildSession(backend);
        await session.signIn(
          email: 'mariam.adel@university.edu',
          password: 'valid_long_passphrase_2026',
        );
        addTearDown(session.dispose);

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(412, 915),
              disableAnimations: true,
            ),
            child: MaterialApp(
              theme: GtTheme.light(),
              home: ProfileDetailScreen(session: session),
            ),
          ),
        );
        await tester.pumpAndSettle();

        ButtonStyleButton uploadBtn() => tester.widget<ButtonStyleButton>(
          find.byKey(const Key('profile_upload_avatar_button')),
        );
        ButtonStyleButton removeBtn() => tester.widget<ButtonStyleButton>(
          find.byKey(const Key('profile_remove_avatar_button')),
        );

        // 1. Picker cancellation is a silent no-op and keeps controls enabled.
        await tester.tap(find.byKey(const Key('profile_upload_avatar_button')));
        await tester.pumpAndSettle();
        expect(find.byType(SnackBar), findsNothing);
        expect(uploadBtn().enabled, isTrue);
        expect(removeBtn().enabled, isTrue);
        expect(backend.avatarUploadCount, 0);

        // 2. Picker failure shows concise sanitized feedback and restores buttons.
        mode = 'throw';
        await tester.tap(find.byKey(const Key('profile_upload_avatar_button')));
        await tester.pumpAndSettle();

        expect(
          find.text('Could not open the photo picker. Please try again.'),
          findsOneWidget,
        );
        expect(
          find.textContaining('synthetic-picker-error-detail'),
          findsNothing,
        );
        expect(find.textContaining('picker_error'), findsNothing);
        expect(uploadBtn().enabled, isTrue);
        expect(removeBtn().enabled, isTrue);
        expect(backend.avatarUploadCount, 0);

        // 3. Oversize (> 2 MiB) check blocks upload before network call.
        mode = 'oversize';
        await tester.tap(find.byKey(const Key('profile_upload_avatar_button')));
        await tester.pumpAndSettle();
        expect(find.text('Avatar must be 2 MiB or smaller.'), findsOneWidget);
        expect(uploadBtn().enabled, isTrue);
        expect(removeBtn().enabled, isTrue);
        expect(backend.avatarUploadCount, 0);
      },
    );

    testWidgets(
      'ProfileDetailScreen disables avatar controls with progress state during upload/remove and recovers on API failure',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(filePickerChannel, (call) async {
          return [
            <String, dynamic>{
              'name': 'avatar.png',
              'path': '/tmp/avatar.png',
              'size': 4,
              'bytes': Uint8List.fromList([1, 2, 3, 4]),
            },
          ];
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(filePickerChannel, null),
        );

        final backend = _M1FakeBackend(hasAvatar: true);
        final session = _buildSession(backend);
        await session.signIn(
          email: 'mariam.adel@university.edu',
          password: 'valid_long_passphrase_2026',
        );
        addTearDown(session.dispose);

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(412, 915),
              disableAnimations: true,
            ),
            child: MaterialApp(
              theme: GtTheme.light(),
              home: ProfileDetailScreen(session: session),
            ),
          ),
        );
        await tester.pumpAndSettle();

        ButtonStyleButton uploadBtn() => tester.widget<ButtonStyleButton>(
          find.byKey(const Key('profile_upload_avatar_button')),
        );
        ButtonStyleButton removeBtn() => tester.widget<ButtonStyleButton>(
          find.byKey(const Key('profile_remove_avatar_button')),
        );

        // 1. In-flight upload disables both controls, shows progress, blocks Remove,
        // and recovers after HTTP 422 validation error.
        backend.avatarUploadGate = Completer<void>();
        backend.avatarUploadStatus = 422;
        await tester.tap(find.byKey(const Key('profile_upload_avatar_button')));
        await tester.pump();

        expect(uploadBtn().enabled, isFalse);
        expect(removeBtn().enabled, isFalse);
        expect(
          find.byKey(const Key('profile_avatar_progress')),
          findsOneWidget,
        );
        expect(find.text('Updating profile photo…'), findsOneWidget);

        // Attempt tapping disabled Remove while upload is running.
        await tester.tap(find.byKey(const Key('profile_remove_avatar_button')));
        await tester.pump();
        expect(backend.avatarDeleteCount, 0);

        backend.avatarUploadGate!.complete();
        await tester.pumpAndSettle();

        expect(backend.avatarUploadCount, 1);
        expect(find.text('Unsupported image format.'), findsOneWidget);
        expect(find.byKey(const Key('profile_avatar_progress')), findsNothing);
        expect(uploadBtn().enabled, isTrue);
        expect(removeBtn().enabled, isTrue);

        // 2. In-flight removal disables both controls, deduplicates taps,
        // and recovers after HTTP 500 error.
        backend.avatarDeleteGate = Completer<void>();
        backend.avatarDeleteStatus = 500;
        await tester.tap(find.byKey(const Key('profile_remove_avatar_button')));
        await tester.pump();

        expect(uploadBtn().enabled, isFalse);
        expect(removeBtn().enabled, isFalse);
        expect(find.text('Removing profile photo…'), findsOneWidget);

        // Duplicate tap while removal is running must not trigger a second DELETE.
        await tester.tap(find.byKey(const Key('profile_remove_avatar_button')));
        await tester.pump();
        expect(backend.avatarDeleteCount, 1);

        backend.avatarDeleteGate!.complete();
        await tester.pumpAndSettle();

        expect(find.text('Could not remove avatar.'), findsOneWidget);
        expect(find.byKey(const Key('profile_avatar_progress')), findsNothing);
        expect(uploadBtn().enabled, isTrue);
        expect(removeBtn().enabled, isTrue);
      },
    );
  });
}
