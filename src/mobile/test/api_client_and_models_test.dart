import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gradtrack_mobile/core/config/app_config.dart';
import 'package:gradtrack_mobile/core/network/api_client.dart';
import 'package:gradtrack_mobile/core/network/api_error.dart';
import 'package:gradtrack_mobile/data/models/focus_models.dart';
import 'package:gradtrack_mobile/data/models/progress_models.dart';
import 'package:gradtrack_mobile/data/models/submission_models.dart';
import 'package:gradtrack_mobile/data/models/task_models.dart';
import 'package:gradtrack_mobile/data/repositories/auth_repository.dart';
import 'package:gradtrack_mobile/data/repositories/focus_repository.dart';
import 'package:gradtrack_mobile/data/repositories/milestone_repository.dart';
import 'package:gradtrack_mobile/data/repositories/task_repository.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('an approved calendar milestone is never overdue or due soon', () {
    CalendarMilestoneItem milestone(String deadline, String review) =>
        CalendarMilestoneItem.fromJson({
          'id': 'ms-1',
          'team_id': 'team-1',
          'title': 'Proposal',
          'due_at': '2026-11-01T12:00:00Z',
          'deadline_status': deadline,
          'review_status': review,
        });

    expect(milestone('overdue', 'approved').isOverdue, isFalse);
    expect(milestone('due_soon', 'approved').isDueSoon, isFalse);
    expect(milestone('overdue', 'returned').isOverdue, isTrue);
    expect(milestone('due_soon', 'not_submitted').isDueSoon, isTrue);
  });

  group('AppConfig', () {
    test('normalizes trailing slashes and validates HTTP/HTTPS URLs', () {
      expect(
        AppConfig.normalizeBaseUrl('http://127.0.0.1:8000///'),
        'http://127.0.0.1:8000',
      );
      expect(AppConfig.validateBaseUrl('http://10.0.2.2:8000'), isNull);
      expect(AppConfig.validateBaseUrl('https://api.gradtrack.test'), isNull);
      expect(AppConfig.validateBaseUrl('ftp://invalid.host'), isNotNull);
      expect(AppConfig.validateBaseUrl(''), isNotNull);
    });
  });

  group('ApiException.fromResponse', () {
    test('parses FastAPI string detail', () {
      final err = ApiException.fromResponse(
        401,
        jsonEncode({'detail': 'Could not validate credentials'}),
      );
      expect(err.isUnauthorized, isTrue);
      expect(err.message, 'Could not validate credentials');
    });

    test('parses FastAPI 422 validation list into fieldErrors', () {
      final err = ApiException.fromResponse(
        422,
        jsonEncode({
          'detail': [
            {
              'loc': ['body', 'password'],
              'msg': 'String should have at least 8 characters',
              'type': 'string_too_short',
            },
          ],
        }),
      );
      expect(err.isValidationError, isTrue);
      expect(
        err.fieldErrors['password'],
        'String should have at least 8 characters',
      );
    });
  });

  group('Models & Repositories with MockClient', () {
    test(
      'AuthRepository sends normalized email and attaches bearer token',
      () async {
        String? seenAuthHeader;
        String? seenPassword;

        final mockHttp = MockClient((request) async {
          seenAuthHeader = request.headers['Authorization'];
          if (request.url.path == '/auth/login') {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            seenPassword = body['password'] as String;
            expect(body['email'], 'student@university.edu');
            return http.Response(
              jsonEncode({
                'access_token': 'tok_123',
                'token_type': 'Bearer',
                'expires_in': 900,
              }),
              200,
            );
          }
          if (request.url.path == '/auth/me') {
            return http.Response(
              jsonEncode({
                'id': '11111111-1111-1111-1111-111111111111',
                'email': 'student@university.edu',
                'display_name': 'Synthetic Student',
                'system_role': 'student',
                'has_avatar': false,
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        });

        String? token;
        final client = ApiClient(
          baseUrl: 'http://127.0.0.1:8000',
          httpClient: mockHttp,
          tokenProvider: () => token,
        );
        final auth = AuthRepository(client);

        final loginResp = await auth.login(
          email: '  Student@University.EDU ',
          password: '  passphrase with spaces!  ',
        );
        expect(seenPassword, '  passphrase with spaces!  ');
        token = loginResp.accessToken;

        final me = await auth.fetchMe();
        expect(seenAuthHeader, 'Bearer tok_123');
        expect(me.displayName, 'Synthetic Student');
        expect(me.firstName, 'Synthetic');
      },
    );

    test('ApiClient triggers onUnauthorized callback on HTTP 401', () async {
      var unauthorizedTriggered = false;
      final client = ApiClient(
        baseUrl: 'http://127.0.0.1:8000',
        httpClient: MockClient(
          (_) async => http.Response('{"detail":"expired"}', 401),
        ),
        onUnauthorized: () async {
          unauthorizedTriggered = true;
        },
      );

      await expectLater(
        () => client.getJson('/auth/me'),
        throwsA(
          isA<ApiException>().having((e) => e.isUnauthorized, '401', true),
        ),
      );
      expect(unauthorizedTriggered, isTrue);
    });

    test('stale HTTP 401 does not sign out a replacement account', () async {
      final requestStarted = Completer<void>();
      final releaseResponse = Completer<void>();
      var currentToken = 'token-alice';
      var unauthorizedTriggered = false;
      final client = ApiClient(
        baseUrl: 'http://127.0.0.1:8000',
        httpClient: MockClient((request) async {
          expect(request.headers['Authorization'], 'Bearer token-alice');
          requestStarted.complete();
          await releaseResponse.future;
          return http.Response('{"detail":"expired"}', 401);
        }),
        tokenProvider: () => currentToken,
        onUnauthorized: () async {
          unauthorizedTriggered = true;
        },
      );

      final pendingRequest = client.getJson('/teams/team-1');
      await requestStarted.future;
      currentToken = 'token-bob';
      releaseResponse.complete();

      await expectLater(
        pendingRequest,
        throwsA(
          isA<ApiException>().having((e) => e.isUnauthorized, '401', true),
        ),
      );
      expect(unauthorizedTriggered, isFalse);
      expect(currentToken, 'token-bob');
    });

    test(
      'Parses CalendarItem union, TeamProgressSummary, and SubmissionVersion',
      () {
        final calTask = CalendarItem.fromJson({
          'kind': 'task',
          'id': 't1',
          'team_id': 'team1',
          'title': 'Write tests',
          'due_at': '2026-12-10T12:00:00Z',
          'status': 'in_progress',
          'priority': 'high',
          'assignee_id': 'u1',
        });
        final calMilestone = CalendarItem.fromJson({
          'kind': 'milestone',
          'id': 'm1',
          'team_id': 'team1',
          'title': 'SRS',
          'due_at': '2026-12-12T12:00:00Z',
          'deadline_status': 'due_soon',
          'review_status': 'returned',
        });
        expect(calTask, isA<CalendarTaskItem>());
        expect(calMilestone, isA<CalendarMilestoneItem>());

        final progress = TeamProgressSummary.fromJson({
          'team_id': 'team1',
          'team_name': 'Team Helios',
          'as_of': '2026-12-08T10:00:00Z',
          'tasks': {
            'total': 10,
            'todo': 2,
            'in_progress': 3,
            'done': 5,
            'overdue': 1,
          },
          'tasks_by_assignee': const [],
          'milestones': {
            'total': 4,
            'scheduled': 2,
            'due_soon': 1,
            'overdue': 1,
            'not_submitted': 1,
            'pending_review': 1,
            'returned': 0,
            'approved': 2,
          },
          'late_submissions': 0,
          'upcoming': const [],
        });
        // 0.6 * (2/4) + 0.4 * (5/10) = 0.5 -> 50%
        expect(progress.overallPercent, 50);

        final version = SubmissionVersion.fromJson({
          'id': 'abcdef12-0000-0000-0000-000000000000',
          'submission_id': 's1',
          'milestone_id': 'm1',
          'team_id': 'team1',
          'version_number': 2,
          'submitted_by': 'u1',
          'submitted_at': '2026-12-08T11:42:00Z',
          'deadline_at_submission': '2026-12-10T23:59:00Z',
          'is_late': false,
          'source_type': 'link',
          'original_filename': null,
          'file_size_bytes': null,
          'media_type': null,
          'url': 'https://example.org/v2',
          'review_status': 'pending_review',
        });
        expect(version.receiptCode, 'GT-SUB-ABCDEF');
        expect(version.reviewStatus, ReviewStatus.pendingReview);
      },
    );

    test('MilestoneRepository getReview returns null on 404', () async {
      final client = ApiClient(
        baseUrl: 'http://127.0.0.1:8000',
        httpClient: MockClient(
          (_) async => http.Response('{"detail":"Review not found"}', 404),
        ),
      );
      final repo = MilestoneRepository(client);
      final review = await repo.getReview(
        teamId: 't1',
        milestoneId: 'm1',
        versionId: 'v1',
      );
      expect(review, isNull);
    });

    test('TaskRepository & FocusRepository map payloads accurately', () async {
      final client = ApiClient(
        baseUrl: 'http://127.0.0.1:8000',
        httpClient: MockClient((request) async {
          if (request.url.path == '/teams/team1/tasks/t1/status') {
            return http.Response(
              jsonEncode({
                'id': 't1',
                'team_id': 'team1',
                'title': 'Wireframe review',
                'description': null,
                'status': 'done',
                'priority': 'high',
                'created_by': 'u1',
                'assignee_id': 'u1',
                'updated_by': 'u1',
                'completed_by': 'u1',
                'due_at': null,
                'estimated_minutes': null,
                'milestone_id': null,
                'parent_task_id': null,
                'completed_at': '2026-12-08T12:00:00Z',
                'created_at': '2026-12-01T12:00:00Z',
                'updated_at': '2026-12-08T12:00:00Z',
              }),
              200,
            );
          }
          if (request.url.path == '/focus-sessions/f1/pause') {
            return http.Response(
              jsonEncode({
                'id': 'f1',
                'user_id': 'u1',
                'task_id': 't1',
                'state': 'paused',
                'started_at': '2026-12-08T10:00:00Z',
                'paused_at': '2026-12-08T10:15:00Z',
                'finished_at': null,
                'active_duration_microseconds': 900000000,
                'active_duration_seconds': 900.0,
                'created_at': '2026-12-08T10:00:00Z',
                'updated_at': '2026-12-08T10:15:00Z',
              }),
              200,
            );
          }
          return http.Response('{}', 404);
        }),
      );

      final taskRepo = TaskRepository(client);
      final updated = await taskRepo.updateTaskStatus(
        teamId: 'team1',
        taskId: 't1',
        status: TaskStatus.done,
      );
      expect(updated.status, TaskStatus.done);
      expect(updated.completedBy, 'u1');

      final focusRepo = FocusRepository(client);
      final paused = await focusRepo.pauseSession('f1');
      expect(paused.state, FocusSessionState.paused);
      expect(
        paused.currentActiveDuration(DateTime.now().toUtc()).inMinutes,
        15,
      );
    });
  });
}
