import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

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
import 'package:gradtrack_mobile/data/models/inventory_models.dart';
import 'package:gradtrack_mobile/data/models/meeting_models.dart';
import 'package:gradtrack_mobile/data/repositories/inventory_repository.dart';
import 'package:gradtrack_mobile/data/repositories/meeting_repository.dart';
import 'package:gradtrack_mobile/state/session_controller.dart';
import 'package:gradtrack_mobile/state/workspace_controller.dart';
import 'package:gradtrack_mobile/ui/screens/inventory_screen.dart';
import 'package:gradtrack_mobile/ui/screens/meetings_screen.dart';
import 'package:gradtrack_mobile/ui/screens/more_profile_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, dynamic> _meetingJson({
  String id = 'meeting-1',
  String teamId = 'team-1',
  String title = 'Design review',
  String notes = 'Review sensor layout.',
  String? creator = 'u-leader',
}) => {
  'id': id,
  'team_id': teamId,
  'title': title,
  'meeting_at': '2026-12-10T09:30:00Z',
  'notes': notes,
  'created_by': creator,
  'created_at': '2026-12-01T10:00:00Z',
  'updated_at': '2026-12-01T10:00:00Z',
};

Map<String, dynamic> _actionJson({
  String id = 'action-1',
  String? taskId = 'task-1',
  String? creator = 'u-leader',
}) => {
  'id': id,
  'meeting_id': 'meeting-1',
  'description': 'Prepare the synthetic demo.',
  'assignee_id': 'u-member',
  'due_at': '2026-12-12T15:00:00Z',
  'task_id': taskId,
  'created_by': creator,
  'created_at': '2026-12-01T10:00:00Z',
  'updated_at': '2026-12-01T10:00:00Z',
};

Map<String, dynamic> _inventoryJson({
  String id = 'item-1',
  String teamId = 'team-1',
  String name = 'Synthetic sensor board',
  String status = 'planned',
  String quantity = '2',
  String? expectedUnitCost = '50.25',
  String? actualUnitCost = '40.00',
}) => {
  'id': id,
  'team_id': teamId,
  'name': name,
  'description': 'Synthetic test component.',
  'quantity': quantity,
  'unit': 'piece',
  'purchase_date': '2026-12-01',
  'status': status,
  'supplier': 'Synthetic supplier',
  'expected_unit_cost': expectedUnitCost,
  'actual_unit_cost': actualUnitCost,
  'product_url': 'https://example.org/item',
  'created_by': 'u-leader',
  'updated_by': 'u-leader',
  'created_at': '2026-12-01T10:00:00Z',
  'updated_at': '2026-12-01T10:00:00Z',
};

Map<String, dynamic> _budgetJson(String teamId) => {
  'team_id': teamId,
  'item_count': 1,
  'expected_total_cost': '100.50',
  'actual_total_cost': '80.00',
  'by_status': [
    for (final status in ['planned', 'ordered', 'received', 'used'])
      {
        'status': status,
        'item_count': status == 'planned' ? 1 : 0,
        'expected_total_cost': status == 'planned' ? '100.50' : '0',
        'actual_total_cost': status == 'planned' ? '80.00' : '0',
      },
  ],
};

class _MeetingInventoryBackend {
  _MeetingInventoryBackend({this.isLeader = true}) {
    meetingsByTeam['team-1'] = [_meetingJson()];
    meetingsByTeam['team-2'] = [
      _meetingJson(
        id: 'meeting-2',
        teamId: 'team-2',
        title: 'Team two planning',
        notes: 'Team two notes.',
      ),
    ];
    inventoryByTeam['team-1'] = [_inventoryJson()];
    inventoryByTeam['team-2'] = [
      _inventoryJson(
        id: 'item-2',
        teamId: 'team-2',
        name: 'Other team component',
      ),
    ];
    decisionsByMeeting['meeting-1'] = [
      {
        'id': 'decision-1',
        'meeting_id': 'meeting-1',
        'description': 'Use the redacted test fixture.',
        'created_by': 'u-leader',
        'created_at': '2026-12-01T10:10:00Z',
      },
    ];
    actionsByMeeting['meeting-1'] = [_actionJson()];
    attachmentsByItem['item-1'] = [
      {
        'id': 'attachment-1',
        'inventory_item_id': 'item-1',
        'uploader_id': 'u-member',
        'original_filename': 'synthetic-receipt.pdf',
        'file_size_bytes': 128,
        'media_type': 'application/pdf',
        'created_at': '2026-12-01T10:00:00Z',
      },
    ];
  }

  final bool isLeader;
  final List<
    ({
      String method,
      String path,
      Map<String, dynamic> body,
      String? authorization,
    })
  >
  calls = [];
  final Map<String, List<Map<String, dynamic>>> meetingsByTeam = {};
  final Map<String, List<Map<String, dynamic>>> decisionsByMeeting = {};
  final Map<String, List<Map<String, dynamic>>> actionsByMeeting = {};
  final Map<String, List<Map<String, dynamic>>> inventoryByTeam = {};
  final Map<String, List<Map<String, dynamic>>> attachmentsByItem = {};
  Future<void>? teamTwoInventoryGate;
  int _nextId = 1;

  String get userId => isLeader ? 'u-leader' : 'u-member';

  Map<String, dynamic> _body(http.BaseRequest request) {
    final isJson = request.headers.entries.any(
      (entry) =>
          entry.key.toLowerCase() == 'content-type' &&
          entry.value.startsWith('application/json'),
    );
    if (request is http.Request && request.body.isNotEmpty && isJson) {
      return jsonDecode(request.body) as Map<String, dynamic>;
    }
    return {};
  }

  String? _authorization(http.BaseRequest request) {
    for (final entry in request.headers.entries) {
      if (entry.key.toLowerCase() == 'authorization') return entry.value;
    }
    return null;
  }

  String _teamId(String path) => path.split('/')[2];

  http.Client createClient() {
    return MockClient((request) async {
      final path = request.url.path;
      final body = _body(request);
      calls.add((
        method: request.method,
        path: path,
        body: body,
        authorization: _authorization(request),
      ));

      if (path == '/auth/login') {
        return http.Response(
          jsonEncode({
            'access_token': 'm4-synthetic-token',
            'token_type': 'Bearer',
            'expires_in': 900,
          }),
          200,
        );
      }
      if (path == '/auth/me') {
        return http.Response(
          jsonEncode({
            'id': userId,
            'email': '$userId@synthetic.example',
            'display_name': isLeader ? 'Synthetic Leader' : 'Synthetic Member',
            'system_role': 'student',
            'student_number': 'SYNTHETIC-01',
            'has_avatar': false,
          }),
          200,
        );
      }
      if (path == '/teams') {
        return http.Response(
          jsonEncode([
            for (final teamId in ['team-1', 'team-2'])
              {
                'id': teamId,
                'name': teamId == 'team-1'
                    ? 'Synthetic Team One'
                    : 'Synthetic Team Two',
                'supervisor_id': null,
                'created_at': '2026-10-01T08:00:00Z',
                'members': [
                  {
                    'user_id': 'u-leader',
                    'role': isLeader ? 'leader' : 'member',
                    'display_name': 'Synthetic Leader',
                    'has_avatar': false,
                  },
                  {
                    'user_id': 'u-member',
                    'role': 'member',
                    'display_name': 'Synthetic Member',
                    'has_avatar': false,
                  },
                ],
              },
          ]),
          200,
        );
      }
      if (path.endsWith('/progress')) {
        final teamId = _teamId(path);
        return http.Response(
          jsonEncode({
            'team_id': teamId,
            'team_name': teamId == 'team-1'
                ? 'Synthetic Team One'
                : 'Synthetic Team Two',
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
      if (path.endsWith('/milestones') ||
          path.endsWith('/calendar') ||
          path == '/notifications' ||
          path == '/focus-sessions') {
        return http.Response(jsonEncode([]), 200);
      }
      if (path.endsWith('/tasks') && request.method == 'GET') {
        return http.Response(
          jsonEncode([
            {
              'id': 'task-1',
              'team_id': _teamId(path),
              'title': 'Prepare a synthetic demo task',
              'description': null,
              'status': 'todo',
              'priority': 'medium',
              'created_by': 'u-leader',
              'assignee_id': 'u-member',
              'updated_by': 'u-leader',
              'completed_by': null,
              'due_at': null,
              'estimated_minutes': null,
              'milestone_id': null,
              'parent_task_id': null,
              'completed_at': null,
              'created_at': '2026-12-01T10:00:00Z',
              'updated_at': '2026-12-01T10:00:00Z',
            },
          ]),
          200,
        );
      }
      if (path.startsWith('/teams/') && path.contains('/meetings')) {
        final parts = path.split('/');
        final teamId = parts[2];
        if (parts.length == 4 && request.method == 'GET') {
          return http.Response(jsonEncode(meetingsByTeam[teamId] ?? []), 200);
        }
        if (parts.length == 4 && request.method == 'POST') {
          final created = _meetingJson(
            id: 'meeting-new-${_nextId++}',
            teamId: teamId,
            title: body['title'] as String,
            notes: body['notes'] as String,
            creator: userId,
          )..['meeting_at'] = body['meeting_at'];
          (meetingsByTeam[teamId] ??= []).insert(0, created);
          return http.Response(jsonEncode(created), 201);
        }
        final meetingId = parts[4];
        final list = meetingsByTeam[teamId] ?? [];
        final index = list.indexWhere((meeting) => meeting['id'] == meetingId);
        if (index < 0) return http.Response('{"detail":"Missing"}', 404);
        if (parts.length == 5 && request.method == 'GET') {
          return http.Response(jsonEncode(list[index]), 200);
        }
        if (parts.length == 5 && request.method == 'PATCH') {
          list[index] = {...list[index], ...body};
          return http.Response(jsonEncode(list[index]), 200);
        }
        if (parts.length == 6 && parts[5] == 'decisions') {
          if (request.method == 'GET') {
            return http.Response(
              jsonEncode(decisionsByMeeting[meetingId] ?? []),
              200,
            );
          }
          final decision = {
            'id': 'decision-new-${_nextId++}',
            'meeting_id': meetingId,
            'description': body['description'],
            'created_by': userId,
            'created_at': '2026-12-06T12:00:00Z',
          };
          (decisionsByMeeting[meetingId] ??= []).add(decision);
          return http.Response(jsonEncode(decision), 201);
        }
        if (parts.length == 6 && parts[5] == 'action-items') {
          if (request.method == 'GET') {
            return http.Response(
              jsonEncode(actionsByMeeting[meetingId] ?? []),
              200,
            );
          }
          final action = {
            ..._actionJson(
              id: 'action-new-${_nextId++}',
              taskId: body['task_id'] as String?,
              creator: userId,
            ),
            'meeting_id': meetingId,
            'description': body['description'],
            'assignee_id': body['assignee_id'],
            'due_at': body['due_at'],
          };
          (actionsByMeeting[meetingId] ??= []).add(action);
          return http.Response(jsonEncode(action), 201);
        }
        if (parts.length == 7 && parts[5] == 'action-items') {
          final actionId = parts[6];
          final actions = actionsByMeeting[meetingId] ?? [];
          final actionIndex = actions.indexWhere(
            (action) => action['id'] == actionId,
          );
          if (actionIndex < 0) {
            return http.Response('{"detail":"Missing"}', 404);
          }
          if (request.method == 'PATCH') {
            actions[actionIndex] = {...actions[actionIndex], ...body};
            return http.Response(jsonEncode(actions[actionIndex]), 200);
          }
          actions.removeAt(actionIndex);
          return http.Response('', 204);
        }
      }
      if (path.startsWith('/teams/') && path.contains('/inventory')) {
        final parts = path.split('/');
        final teamId = parts[2];
        final items = inventoryByTeam[teamId] ?? [];
        if (parts.length == 4 && request.method == 'GET') {
          if (teamId == 'team-2' && teamTwoInventoryGate != null) {
            await teamTwoInventoryGate;
          }
          final filter = request.url.queryParameters['status'];
          return http.Response(
            jsonEncode(
              filter == null
                  ? items
                  : items.where((item) => item['status'] == filter).toList(),
            ),
            200,
          );
        }
        if (parts.length == 5 && parts[4] == 'summary') {
          return http.Response(jsonEncode(_budgetJson(teamId)), 200);
        }
        if (parts.length == 4 && request.method == 'POST') {
          final created = {
            ..._inventoryJson(
              id: 'item-new-${_nextId++}',
              teamId: teamId,
              name: body['name'] as String,
              status: body['status'] as String? ?? 'planned',
              quantity: body['quantity'].toString(),
              expectedUnitCost: body['expected_unit_cost']?.toString(),
              actualUnitCost: body['actual_unit_cost']?.toString(),
            ),
            ...body,
            'created_by': userId,
            'updated_by': userId,
          };
          items.add(created);
          return http.Response(jsonEncode(created), 201);
        }
        final itemId = parts[4];
        final index = items.indexWhere((item) => item['id'] == itemId);
        if (index < 0) return http.Response('{"detail":"Missing"}', 404);
        if (parts.length == 5 && request.method == 'GET') {
          return http.Response(jsonEncode(items[index]), 200);
        }
        if (parts.length == 5 && request.method == 'PATCH') {
          items[index] = {...items[index], ...body, 'updated_by': userId};
          return http.Response(jsonEncode(items[index]), 200);
        }
        if (parts.length == 6 && parts[5] == 'status') {
          items[index]['status'] = body['status'];
          items[index]['updated_by'] = userId;
          return http.Response(jsonEncode(items[index]), 200);
        }
        if (parts.length == 6 && parts[5] == 'attachments') {
          if (request.method == 'GET') {
            return http.Response(
              jsonEncode(attachmentsByItem[itemId] ?? []),
              200,
            );
          }
          final attachment = {
            'id': 'attachment-new-${_nextId++}',
            'inventory_item_id': itemId,
            'uploader_id': userId,
            'original_filename': 'synthetic-upload.pdf',
            'file_size_bytes': 32,
            'media_type': 'application/pdf',
            'created_at': '2026-12-06T12:00:00Z',
          };
          (attachmentsByItem[itemId] ??= []).add(attachment);
          return http.Response(jsonEncode(attachment), 201);
        }
        if (parts.length == 8 &&
            parts[5] == 'attachments' &&
            parts[7] == 'download') {
          return http.Response.bytes(utf8.encode('Synthetic receipt'), 200);
        }
        if (parts.length == 5 && request.method == 'DELETE') {
          items.removeAt(index);
          return http.Response('', 204);
        }
      }
      return http.Response('{"detail":"Not found"}', 404);
    });
  }
}

SessionController _buildSession(_MeetingInventoryBackend backend) {
  late SessionController session;
  final client = ApiClient(
    baseUrl: 'http://127.0.0.1:8000',
    httpClient: backend.createClient(),
    tokenProvider: () => 'm4-synthetic-token',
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

  group('Phase M4 API models and repositories', () {
    test(
      'parses team meeting, action item, inventory decimals and status totals',
      () {
        final meeting = ProjectMeeting.fromJson(_meetingJson());
        final action = MeetingActionItem.fromJson(_actionJson());
        final item = InventoryItem.fromJson(_inventoryJson());
        final summary = InventoryBudgetSummary.fromJson(_budgetJson('team-1'));

        expect(meeting.meetingAt.isUtc, isTrue);
        expect(meeting.notes, 'Review sensor layout.');
        expect(action.taskId, 'task-1');
        expect(action.assigneeId, 'u-member');
        expect(item.quantity, '2');
        expect(item.expectedUnitCost, '50.25');
        expect(item.status, InventoryStatus.planned);
        expect(summary.expectedTotalCost, '100.50');
        expect(summary.byStatus, hasLength(4));
      },
    );

    test('meeting repository uses team routes, UTC timestamps and existing task links', () async {
      final calls = <({String method, Uri uri, Map<String, dynamic> body})>[];
      final client = ApiClient(
        baseUrl: 'https://api.example.test',
        httpClient: MockClient((request) async {
          final body = request.body.isNotEmpty
              ? jsonDecode(request.body) as Map<String, dynamic>
              : <String, dynamic>{};
          calls.add((method: request.method, uri: request.url, body: body));
          if (request.method == 'GET' &&
              request.url.path.endsWith('/meetings')) {
            return http.Response(jsonEncode([_meetingJson()]), 200);
          }
          if (request.url.path.endsWith('/action-items')) {
            return http.Response(jsonEncode(_actionJson()), 201);
          }
          return http.Response(jsonEncode(_meetingJson()), 201);
        }),
      );
      final repository = MeetingRepository(client);

      final meetings = await repository.listMeetings(
        'team-1',
        limit: 10,
        offset: 5,
      );
      final created = await repository.createMeeting(
        teamId: 'team-1',
        title: 'Planning',
        meetingAt: DateTime(2026, 12, 6, 11, 0),
        notes: 'Plan the synthetic demo.',
      );
      final action = await repository.createActionItem(
        teamId: 'team-1',
        meetingId: 'meeting-1',
        description: 'Prepare a demo task.',
        assigneeId: 'u-member',
        dueAt: DateTime(2026, 12, 12, 12),
        taskId: 'task-1',
      );

      expect(meetings.single.title, 'Design review');
      expect(created.teamId, 'team-1');
      expect(action.taskId, 'task-1');
      expect(calls[0].uri.path, '/teams/team-1/meetings');
      expect(calls[0].uri.queryParameters, {'limit': '10', 'offset': '5'});
      expect(calls[1].body['meeting_at'], endsWith('Z'));
      expect(
        calls[2].uri.path,
        '/teams/team-1/meetings/meeting-1/action-items',
      );
      expect(calls[2].body['task_id'], 'task-1');
      expect(calls.every((call) => call.uri.scheme == 'https'), isTrue);
    });

    test('inventory repository preserves decimal strings and uses private attachment routes', () async {
      final calls = <({String method, Uri uri, Map<String, String> headers})>[];
      final client = ApiClient(
        baseUrl: 'https://api.example.test',
        httpClient: MockClient((request) async {
          calls.add((
            method: request.method,
            uri: request.url,
            headers: request.headers,
          ));
          if (request.method == 'GET' &&
              request.url.path == '/teams/team-1/inventory') {
            return http.Response(jsonEncode([_inventoryJson()]), 200);
          }
          if (request.url.path.endsWith('/summary')) {
            return http.Response(jsonEncode(_budgetJson('team-1')), 200);
          }
          if (request.url.path.endsWith('/download')) {
            return http.Response.bytes([1, 2, 3], 200);
          }
          if (request.method == 'POST' &&
              request.url.path.endsWith('/attachments')) {
            return http.Response(
              jsonEncode({
                'id': 'attachment-1',
                'inventory_item_id': 'item-1',
                'uploader_id': 'u-member',
                'original_filename': 'synthetic-receipt.pdf',
                'file_size_bytes': 3,
                'media_type': 'application/pdf',
                'created_at': '2026-12-01T10:00:00Z',
              }),
              201,
            );
          }
          return http.Response(jsonEncode(_inventoryJson()), 200);
        }),
      );
      final repository = InventoryRepository(client);

      final items = await repository.listItems(
        'team-1',
        status: InventoryStatus.received,
      );
      final summary = await repository.getSummary('team-1');
      final attachment = await repository.uploadAttachment(
        teamId: 'team-1',
        itemId: 'item-1',
        filename: 'synthetic-receipt.pdf',
        bytes: [37, 80, 68, 70],
        contentType: 'application/pdf',
      );
      final bytes = await repository.downloadAttachment(
        teamId: 'team-1',
        itemId: 'item-1',
        attachmentId: 'attachment-1',
      );

      expect(items.single.actualUnitCost, '40.00');
      expect(summary.expectedTotalCost, '100.50');
      expect(attachment.originalFilename, 'synthetic-receipt.pdf');
      expect(bytes, [1, 2, 3]);
      expect(calls[0].uri.queryParameters, {'status': 'received'});
      expect(
        calls[2].headers['content-type'],
        startsWith('multipart/form-data'),
      );
      expect(
        calls[3].uri.path,
        '/teams/team-1/inventory/item-1/attachments/attachment-1/download',
      );
    });
  });

  group('Phase M4 Meetings mobile flows', () {
    testWidgets('More hub opens meetings and purchases', (tester) async {
      final backend = _MeetingInventoryBackend();
      final session = _buildSession(backend);
      await session.signIn(
        email: 'leader@synthetic.example',
        password: 'synthetic-password-2026',
      );
      final workspace = WorkspaceController(session);
      await workspace.ensureLoaded();
      addTearDown(() {
        workspace.dispose();
        session.dispose();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: GtTheme.light(),
          home: MoreProfileScreen(session: session, workspace: workspace),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('more_tile_meetings')), findsOneWidget);
      expect(find.byKey(const Key('more_tile_purchases')), findsOneWidget);

      await tester.tap(find.byKey(const Key('more_tile_meetings')));
      await tester.pumpAndSettle();
      expect(find.text('Meetings'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('more_tile_purchases')));
      await tester.pumpAndSettle();
      expect(find.text('Purchases'), findsOneWidget);
    });

    testWidgets(
      'creates a meeting, loads decisions and action items, and links an existing task',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        final backend = _MeetingInventoryBackend();
        final session = _buildSession(backend);
        await session.signIn(
          email: 'leader@synthetic.example',
          password: 'synthetic-password-2026',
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
              home: MeetingsScreen(session: session, workspace: workspace),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Design review'), findsOneWidget);
        expect(find.byKey(const Key('meetings_create')), findsOneWidget);

        await tester.tap(find.byKey(const Key('meeting_meeting-1')));
        await tester.pumpAndSettle();
        expect(find.text('Review sensor layout.'), findsOneWidget);
        expect(find.text('Use the redacted test fixture.'), findsOneWidget);
        expect(
          find.textContaining('Prepare the synthetic demo.'),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('meeting_add_decision')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('meeting_decision_input')),
          'Keep the synthetic test isolated.',
        );
        await tester.tap(find.text('Save decision'));
        await tester.pumpAndSettle();
        expect(find.text('Keep the synthetic test isolated.'), findsOneWidget);

        await tester.tap(find.byKey(const Key('meeting_add_action')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('meeting_action_description')),
          'Prepare the wired demo.',
        );
        await tester.tap(find.byKey(const Key('meeting_action_task')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Prepare a synthetic demo task').last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('meeting_action_save')));
        await tester.pumpAndSettle();
        expect(find.text('Prepare the wired demo.'), findsOneWidget);
        expect(
          backend.calls.any(
            (call) =>
                call.method == 'POST' &&
                call.path == '/teams/team-1/meetings/meeting-1/action-items' &&
                call.body['task_id'] == 'task-1',
          ),
          isTrue,
        );
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('meetings_create')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('meeting_title_input')),
          'Synthetic planning session',
        );
        await tester.enterText(
          find.byKey(const Key('meeting_notes_input')),
          'Assign the next test tasks.',
        );
        await tester.tap(find.byKey(const Key('meeting_save_button')));
        await tester.pumpAndSettle();
        expect(find.text('Synthetic planning session'), findsOneWidget);
        expect(
          backend.calls.any(
            (call) =>
                call.method == 'POST' &&
                call.path == '/teams/team-1/meetings' &&
                call.body['notes'] == 'Assign the next test tasks.',
          ),
          isTrue,
        );
      },
    );

    testWidgets(
      'team switch clears the previous meeting list before showing the new team',
      (tester) async {
        final backend = _MeetingInventoryBackend();
        final session = _buildSession(backend);
        await session.signIn(
          email: 'leader@synthetic.example',
          password: 'synthetic-password-2026',
        );
        final workspace = WorkspaceController(session);
        addTearDown(() {
          workspace.dispose();
          session.dispose();
        });
        await tester.pumpWidget(
          MaterialApp(
            theme: GtTheme.light(),
            home: MeetingsScreen(session: session, workspace: workspace),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Design review'), findsOneWidget);

        session.selectTeam('team-2');
        await tester.pump();
        expect(find.text('Design review'), findsNothing);
        await tester.pumpAndSettle();
        expect(find.text('Team two planning'), findsOneWidget);
        expect(find.text('Design review'), findsNothing);
      },
    );
  });

  group('Phase M4 Inventory mobile flows', () {
    testWidgets('Purchases status filters wrap fully inside narrow screens', (
      tester,
    ) async {
      final backend = _MeetingInventoryBackend();
      final session = _buildSession(backend);
      await session.signIn(
        email: 'leader@synthetic.example',
        password: 'synthetic-password-2026',
      );
      addTearDown(session.dispose);

      for (final size in const [Size(360, 800), Size(412, 915)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(size: size, disableAnimations: true),
            child: MaterialApp(
              theme: GtTheme.light(),
              home: InventoryScreen(session: session),
            ),
          ),
        );
        await tester.pumpAndSettle();

        for (final filterKey in const [
          Key('inventory_filter_all'),
          Key('inventory_filter_planned'),
          Key('inventory_filter_ordered'),
          Key('inventory_filter_received'),
          Key('inventory_filter_used'),
        ]) {
          final filterRect = tester.getRect(find.byKey(filterKey));
          expect(filterRect.left, greaterThanOrEqualTo(0));
          expect(
            filterRect.right,
            lessThanOrEqualTo(size.width),
            reason: '$filterKey should fit at $size',
          );
        }
        expect(tester.takeException(), isNull);
      }

      await tester.tap(find.byKey(const Key('inventory_filter_used')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      tester.view.reset();
    });

    testWidgets(
      'leader creates an item, views its private receipt, and downloads through the authorized route',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        final backend = _MeetingInventoryBackend();
        final session = _buildSession(backend);
        await session.signIn(
          email: 'leader@synthetic.example',
          password: 'synthetic-password-2026',
        );
        addTearDown(session.dispose);
        var pickerInvoked = false;
        PickedFileHelper.debugPickFilesOverride =
            ({
              required List<String> allowedExtensions,
              required bool withData,
              required bool withReadStream,
            }) async {
              pickerInvoked = true;
              return FilePickerResult([
                PlatformFile(
                  name: 'synthetic-upload.pdf',
                  size: 4,
                  readStream: Stream<List<int>>.fromIterable([
                    Uint8List.fromList([37, 80, 68, 70]),
                  ]),
                ),
              ]);
            };
        addTearDown(() => PickedFileHelper.debugPickFilesOverride = null);

        await tester.pumpWidget(
          MaterialApp(
            theme: GtTheme.light(),
            home: InventoryScreen(session: session),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('EGP 100.50'), findsOneWidget);
        expect(find.byKey(const Key('inventory_create')), findsOneWidget);

        await tester.tap(find.byKey(const Key('inventory_create')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('inventory_name_input')),
          'Synthetic test board',
        );
        await tester.enterText(
          find.byKey(const Key('inventory_quantity_input')),
          '0',
        );
        await tester.enterText(
          find.byKey(const Key('inventory_expected_cost_input')),
          '12.345',
        );
        await tester.enterText(
          find.byKey(const Key('inventory_actual_cost_input')),
          '10.25',
        );
        await tester.tap(find.byKey(const Key('inventory_save_button')));
        await tester.pumpAndSettle();
        expect(
          find.text('Quantity must be greater than zero.'),
          findsOneWidget,
        );
        expect(
          backend.calls.any(
            (call) =>
                call.method == 'POST' && call.path == '/teams/team-1/inventory',
          ),
          isFalse,
        );
        await tester.enterText(
          find.byKey(const Key('inventory_quantity_input')),
          '3.5',
        );
        await tester.enterText(
          find.byKey(const Key('inventory_expected_cost_input')),
          '12.40',
        );
        await tester.tap(find.byKey(const Key('inventory_save_button')));
        await tester.pumpAndSettle();
        expect(find.text('Synthetic test board'), findsOneWidget);
        expect(
          backend.calls.any(
            (call) =>
                call.method == 'POST' &&
                call.path == '/teams/team-1/inventory' &&
                call.body['quantity'] == '3.5' &&
                call.body['expected_unit_cost'] == '12.40',
          ),
          isTrue,
        );

        await tester.pump(const Duration(seconds: 5));
        await tester.tap(find.byKey(const Key('inventory_item_item-1')));
        await tester.pumpAndSettle();
        expect(find.text('synthetic-receipt.pdf'), findsOneWidget);
        await tester.ensureVisible(
          find.byKey(const Key('inventory_upload_attachment')),
        );
        await tester.tap(find.byKey(const Key('inventory_upload_attachment')));
        await tester.pumpAndSettle();
        expect(pickerInvoked, isTrue);
        expect(
          backend.calls.any(
            (call) =>
                call.method == 'POST' &&
                call.path == '/teams/team-1/inventory/item-1/attachments',
          ),
          isTrue,
        );
        expect(find.text('synthetic-upload.pdf'), findsOneWidget);
        await tester.tap(
          find.byKey(const Key('inventory_attachment_download_attachment-1')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('synthetic-receipt.pdf'), findsNWidgets(2));
        expect(
          backend.calls.any(
            (call) => call.method == 'GET' && call.path == '/teams/team-1/inventory/item-1/attachments/attachment-1/download',
          ),
          isTrue,
        );
        expect(
          backend.calls
              .where(
                (call) =>
                    call.path.endsWith('/attachments/attachment-1/download'),
              )
              .single
              .authorization,
          'Bearer m4-synthetic-token',
        );
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'team switch ignores a slower inventory response from the previous team',
      (tester) async {
        final backend = _MeetingInventoryBackend();
        final delayedTeamTwoResponse = Completer<void>();
        backend.teamTwoInventoryGate = delayedTeamTwoResponse.future;
        final session = _buildSession(backend);
        await session.signIn(
          email: 'leader@synthetic.example',
          password: 'synthetic-password-2026',
        );
        addTearDown(session.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: GtTheme.light(),
            home: InventoryScreen(session: session),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Synthetic sensor board'), findsOneWidget);

        session.selectTeam('team-2');
        await tester.pump();
        session.selectTeam('team-1');
        await tester.pumpAndSettle();
        expect(find.text('Synthetic sensor board'), findsOneWidget);
        expect(find.text('Other team component'), findsNothing);

        delayedTeamTwoResponse.complete();
        await tester.pump();
        await tester.pumpAndSettle();
        expect(find.text('Synthetic sensor board'), findsOneWidget);
        expect(find.text('Other team component'), findsNothing);
      },
    );

    testWidgets(
      'member cannot create or edit inventory details but can update procurement status',
      (tester) async {
        final backend = _MeetingInventoryBackend(isLeader: false);
        final session = _buildSession(backend);
        await session.signIn(
          email: 'member@synthetic.example',
          password: 'synthetic-password-2026',
        );
        addTearDown(session.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: GtTheme.light(),
            home: InventoryScreen(session: session),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('inventory_create')), findsNothing);
        await tester.tap(find.byKey(const Key('inventory_item_item-1')));
        await tester.pumpAndSettle();
        expect(find.text('Edit item'), findsNothing);
        expect(find.text('Delete item'), findsNothing);
        await tester.tap(find.byKey(const Key('inventory_update_status')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Received'));
        await tester.tap(find.text('Update status'));
        await tester.pumpAndSettle();
        expect(find.text('Received'), findsOneWidget);
        expect(
          backend.calls.any(
            (call) =>
                call.method == 'PATCH' &&
                call.path == '/teams/team-1/inventory/item-1/status' &&
                call.body['status'] == 'received',
          ),
          isTrue,
        );
      },
    );
  });
}
