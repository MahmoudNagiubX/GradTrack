import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gradtrack_mobile/core/config/app_config.dart';
import 'package:gradtrack_mobile/core/network/api_client.dart';
import 'package:gradtrack_mobile/core/storage/picked_file_helper.dart';
import 'package:gradtrack_mobile/core/storage/preferences_storage.dart';
import 'package:gradtrack_mobile/core/storage/token_storage.dart';
import 'package:gradtrack_mobile/core/theme/gt_theme.dart';
import 'package:gradtrack_mobile/data/models/task_models.dart';
import 'package:gradtrack_mobile/state/session_controller.dart';
import 'package:gradtrack_mobile/state/workspace_controller.dart';
import 'package:gradtrack_mobile/ui/screens/task_detail_sheet.dart';
import 'package:gradtrack_mobile/ui/screens/tasks_screen.dart';
import 'package:gradtrack_mobile/ui/widgets/gt_illustrations.dart';
import 'package:gradtrack_mobile/ui/widgets/gt_progress_ring.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _TasksFakeBackend {
  String currentUserId = 'u-leader';
  String currentUserName = 'Team Lead';
  String currentUserEmail = 'lead@university.example';

  bool failCreateTask = false;
  bool failUpdateTask = false;
  int checklistPatchCount = 0;
  int downloadCount = 0;
  Completer<void>? checklistPatchGate;
  Map<String, dynamic>? lastCreatePayload;
  Map<String, dynamic>? lastPatchPayload;

  final List<Map<String, dynamic>> tasks = [
    {
      'id': 'task-1',
      'team_id': 'team-1',
      'title': 'Wire INA219 current sensor',
      'description': 'Verify I2C readings on bench.',
      'status': 'in_progress',
      'priority': 'high',
      'created_by': 'u-leader',
      'assignee_id': 'u-leader',
      'updated_by': 'u-leader',
      'completed_by': null,
      'due_at': DateTime.now()
          .toUtc()
          .subtract(const Duration(hours: 2))
          .toIso8601String(),
      'estimated_minutes': 45,
      'milestone_id': 'ms-1',
      'parent_task_id': null,
      'completed_at': null,
      'created_at': '2026-12-01T10:00:00Z',
      'updated_at': '2026-12-02T10:00:00Z',
    },
    {
      'id': 'task-2',
      'team_id': 'team-1',
      'title': 'Draft schema migration',
      'description': 'Prepare Alembic migration.',
      'status': 'todo',
      'priority': 'low',
      'created_by': 'u-leader',
      'assignee_id': 'u-member',
      'updated_by': 'u-leader',
      'completed_by': null,
      'due_at': DateTime.now()
          .toUtc()
          .add(const Duration(days: 5))
          .toIso8601String(),
      'estimated_minutes': 30,
      'milestone_id': null,
      'parent_task_id': null,
      'completed_at': null,
      'created_at': '2026-12-01T11:00:00Z',
      'updated_at': '2026-12-01T11:00:00Z',
    },
  ];

  final List<Map<String, dynamic>> checklistItems = [
    {
      'id': 'chk-1',
      'task_id': 'task-1',
      'item_text': 'Confirm SDA/SCL pins',
      'is_done': false,
      'created_by': 'u-leader',
      'completed_by': null,
      'completed_at': null,
      'created_at': '2026-12-01T10:05:00Z',
      'updated_at': '2026-12-01T10:05:00Z',
    },
  ];

  final List<Map<String, dynamic>> comments = [
    {
      'id': 'cmt-1',
      'task_id': 'task-1',
      'author_id': 'u-member',
      'author_name': 'Teammate One',
      'content': 'Pins 21 and 22 are wired.',
      'created_at': '2026-12-02T12:00:00Z',
    },
  ];

  final List<Map<String, dynamic>> attachments = [
    {
      'id': 'att-1',
      'task_id': 'task-1',
      'uploader_id': 'u-member',
      'uploader_name': 'Teammate One',
      'original_filename': 'sensor_notes.txt',
      'file_size_bytes': 19,
      'media_type': 'text/plain',
      'created_at': '2026-12-02T12:15:00Z',
    },
  ];

  final List<Map<String, dynamic>> activity = [
    {
      'id': 'act-1',
      'task_id': 'task-1',
      'actor_id': 'u-leader',
      'actor_name': 'Team Lead',
      'event_type': 'created',
      'old_value': null,
      'new_value': 'todo',
      'details': 'Task created',
      'created_at': '2026-12-01T10:00:00Z',
    },
  ];

  http.Client createClient() {
    return MockClient((request) async {
      final path = request.url.path;
      final method = request.method;

      if (path == '/auth/login' && method == 'POST') {
        return http.Response(
          jsonEncode({
            'access_token': 'tok-$currentUserId',
            'token_type': 'Bearer',
            'expires_in': 900,
          }),
          200,
        );
      }
      if (path == '/auth/me' && method == 'GET') {
        return http.Response(
          jsonEncode({
            'id': currentUserId,
            'email': currentUserEmail,
            'display_name': currentUserName,
            'student_number': '202300101',
            'system_role': 'student',
            'has_avatar': false,
          }),
          200,
        );
      }
      if (path == '/teams' && method == 'GET') {
        return http.Response(
          jsonEncode([
            {
              'id': 'team-1',
              'name': 'Team Atlas',
              'created_at': '2026-11-01T10:00:00Z',
              'supervisor_id': 'u-sup',
              'members': [
                {
                  'user_id': 'u-leader',
                  'display_name': 'Team Lead',
                  'role': 'leader',
                  'has_avatar': false,
                },
                {
                  'user_id': 'u-member',
                  'display_name': 'Teammate One',
                  'role': 'member',
                  'has_avatar': false,
                },
              ],
            },
          ]),
          200,
        );
      }
      if (path == '/teams/team-1/progress' && method == 'GET') {
        final done = tasks.where((t) => t['status'] == 'done').length;
        return http.Response(
          jsonEncode({
            'team_id': 'team-1',
            'team_name': 'Team Atlas',
            'as_of': '2026-12-06T12:00:00Z',
            'late_submissions': 0,
            'milestones': {
              'total': 1,
              'scheduled': 1,
              'due_soon': 0,
              'overdue': 0,
              'not_submitted': 1,
              'pending_review': 0,
              'returned': 0,
              'approved': 0,
            },
            'tasks': {
              'total': tasks.length,
              'todo': tasks.where((t) => t['status'] == 'todo').length,
              'in_progress': tasks
                  .where((t) => t['status'] == 'in_progress')
                  .length,
              'done': done,
              'overdue': 1,
            },
            'tasks_by_assignee': const [],
            'upcoming': const [],
          }),
          200,
        );
      }
      if (path == '/teams/team-1/milestones' && method == 'GET') {
        return http.Response(
          jsonEncode([
            {
              'id': 'ms-1',
              'team_id': 'team-1',
              'name': 'Prototype Sprint 1',
              'description': 'Hardware integration milestone',
              'due_at': '2026-12-20T23:59:00Z',
              'deadline_status': 'scheduled',
              'created_at': '2026-11-01T10:00:00Z',
              'updated_at': '2026-11-01T10:00:00Z',
            },
          ]),
          200,
        );
      }
      if (path == '/teams/team-1/milestones/ms-1/submissions') {
        return http.Response('[]', 200);
      }
      if (path == '/teams/team-1/calendar') {
        return http.Response('[]', 200);
      }
      if (path == '/notifications') {
        return http.Response('[]', 200);
      }
      if (path == '/focus-sessions') {
        return http.Response('[]', 200);
      }
      if (path == '/teams/team-1/tasks' && method == 'GET') {
        return http.Response(jsonEncode(tasks), 200);
      }
      if (path == '/teams/team-1/tasks' && method == 'POST') {
        if (failCreateTask) {
          return http.Response(
            jsonEncode({'detail': 'Could not create task.'}),
            422,
          );
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        lastCreatePayload = body;
        final created = {
          'id': 'task-${tasks.length + 1}',
          'team_id': 'team-1',
          'title': body['title'],
          'description': body['description'],
          'status': 'todo',
          'priority': body['priority'] ?? 'medium',
          'created_by': currentUserId,
          'assignee_id': body['assignee_id'],
          'updated_by': currentUserId,
          'completed_by': null,
          'due_at': body['due_at'],
          'estimated_minutes': body['estimated_minutes'],
          'milestone_id': body['milestone_id'],
          'parent_task_id': null,
          'completed_at': null,
          'created_at': '2026-12-06T12:00:00Z',
          'updated_at': '2026-12-06T12:00:00Z',
        };
        tasks.add(created);
        return http.Response(jsonEncode(created), 201);
      }
      if (path == '/teams/team-1/tasks/task-1' && method == 'GET') {
        final t = tasks.firstWhere((e) => e['id'] == 'task-1');
        return http.Response(
          jsonEncode({
            ...t,
            'checklist_items': checklistItems,
            'subtasks': const [],
          }),
          200,
        );
      }
      if (path == '/teams/team-1/tasks/task-1' && method == 'PATCH') {
        if (failUpdateTask) {
          return http.Response(
            jsonEncode({'detail': 'Only team leaders can perform this action'}),
            403,
          );
        }
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        lastPatchPayload = body;
        final idx = tasks.indexWhere((e) => e['id'] == 'task-1');
        final updated = Map<String, dynamic>.from(tasks[idx]);
        for (final entry in body.entries) {
          updated[entry.key] = entry.value;
        }
        updated['updated_at'] = '2026-12-06T12:30:00Z';
        tasks[idx] = updated;
        activity.add({
          'id': 'act-${activity.length + 1}',
          'task_id': 'task-1',
          'actor_id': currentUserId,
          'actor_name': currentUserName,
          'event_type': 'updated',
          'old_value': null,
          'new_value': null,
          'details': 'Updated: title',
          'created_at': '2026-12-06T12:30:00Z',
        });
        return http.Response(jsonEncode(updated), 200);
      }
      if (path.startsWith('/teams/team-1/tasks/') &&
          path.endsWith('/status') &&
          method == 'PATCH') {
        final id = path.split('/')[4];
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final idx = tasks.indexWhere((e) => e['id'] == id);
        final updated = Map<String, dynamic>.from(tasks[idx]);
        updated['status'] = body['status'];
        updated['updated_at'] = '2026-12-06T12:35:00Z';
        tasks[idx] = updated;
        return http.Response(jsonEncode(updated), 200);
      }
      if (path == '/teams/team-1/tasks/task-1/checklist' && method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final item = {
          'id': 'chk-${checklistItems.length + 1}',
          'task_id': 'task-1',
          'item_text': body['item_text'],
          'is_done': false,
          'created_by': currentUserId,
          'completed_by': null,
          'completed_at': null,
          'created_at': '2026-12-06T12:40:00Z',
          'updated_at': '2026-12-06T12:40:00Z',
        };
        checklistItems.add(item);
        return http.Response(jsonEncode(item), 201);
      }
      if (path.startsWith('/teams/team-1/tasks/task-1/checklist/') &&
          method == 'PATCH') {
        checklistPatchCount++;
        if (checklistPatchGate != null) {
          await checklistPatchGate!.future;
        }
        final itemId = path.split('/').last;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final idx = checklistItems.indexWhere((e) => e['id'] == itemId);
        final updated = Map<String, dynamic>.from(checklistItems[idx]);
        if (body.containsKey('is_done')) updated['is_done'] = body['is_done'];
        if (body.containsKey('item_text')) {
          updated['item_text'] = body['item_text'];
        }
        checklistItems[idx] = updated;
        return http.Response(jsonEncode(updated), 200);
      }
      if (path == '/teams/team-1/tasks/task-1/comments' && method == 'GET') {
        return http.Response(jsonEncode(comments), 200);
      }
      if (path == '/teams/team-1/tasks/task-1/comments' && method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final created = {
          'id': 'cmt-${comments.length + 1}',
          'task_id': 'task-1',
          'author_id': currentUserId,
          'author_name': currentUserName,
          'content': body['content'],
          'created_at': '2026-12-06T12:45:00Z',
        };
        comments.add(created);
        return http.Response(jsonEncode(created), 201);
      }
      if (path == '/teams/team-1/tasks/task-1/activity' && method == 'GET') {
        return http.Response(jsonEncode(activity), 200);
      }
      if (path == '/teams/team-1/tasks/task-1/attachments' && method == 'GET') {
        return http.Response(jsonEncode(attachments), 200);
      }
      if (path == '/teams/team-1/tasks/task-1/attachments' &&
          method == 'POST') {
        final created = {
          'id': 'att-${attachments.length + 1}',
          'task_id': 'task-1',
          'uploader_id': currentUserId,
          'uploader_name': currentUserName,
          'original_filename': 'bench_note.txt',
          'file_size_bytes': 12,
          'media_type': 'text/plain',
          'created_at': '2026-12-06T12:50:00Z',
        };
        attachments.add(created);
        return http.Response(jsonEncode(created), 201);
      }
      if (path == '/teams/team-1/tasks/task-1/attachments/att-1/download' &&
          method == 'GET') {
        downloadCount++;
        return http.Response.bytes(utf8.encode('Calibrated 3.31V OK'), 200);
      }
      return http.Response('{"detail":"Not found"}', 404);
    });
  }
}

SessionController _buildSession(_TasksFakeBackend backend) {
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

  group('Phase M3 Group 1 — TasksScreen & TaskDetailSheet', () {
    const filePickerChannel = MethodChannel(
      'miguelruivo.flutter.plugins.filepicker',
    );

    test('PickedFileHelper enforces bounded stream reading, MethodChannel flags, and runtime-gated Android/iOS cache cleanup', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final tempDir = Directory.systemTemp.createTempSync('gt_m3_picked_unit_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final siblingDir = Directory(
        '${tempDir.path}/cache/file_picker/1733489099999',
      )..createSync(recursive: true);
      final siblingFile = File('${siblingDir.path}/keep.pdf')
        ..writeAsBytesSync(const [37, 80, 68, 70]);

      File stageFile(String subdir, String name, List<int> bytes) {
        final dir = Directory('${tempDir.path}/$subdir')
          ..createSync(recursive: true);
        return File('${dir.path}/$name')..writeAsBytesSync(bytes);
      }

      final desktopOrig = stageFile(
        'cache/file_picker/1733489000001',
        'desktop_orig.txt',
        utf8.encode('desktop keep'),
      );
      final desktopPicked = PlatformFile(
        name: 'desktop_orig.txt',
        path: desktopOrig.path,
        size: desktopOrig.lengthSync(),
        identifier: 'content://com.android.providers.downloads/document/1',
      );
      for (final desktopPlatform in [
        TargetPlatform.windows,
        TargetPlatform.macOS,
        TargetPlatform.linux,
      ]) {
        expect(
          PickedFileHelper.cleanupPickedCacheFile(
            desktopPicked,
            testPlatformOverride: desktopPlatform,
          ),
          isFalse,
        );
        expect(desktopOrig.existsSync(), isTrue);
      }

      var channelMode = 'valid';
      File? cachedFile;
      var seenWithData = true;
      List<dynamic>? seenAllowedExtensions;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(filePickerChannel, (call) async {
        final args = call.arguments as Map<dynamic, dynamic>?;
        seenWithData = args?['withData'] as bool? ?? true;
        seenAllowedExtensions = args?['allowedExtensions'] as List<dynamic>?;
        if (channelMode == 'invalid') {
          cachedFile = stageFile(
            'cache/file_picker/1733489000010',
            'bad.exe',
            const [77, 90],
          );
          return [
            <String, dynamic>{
              'name': 'bad.exe',
              'path': cachedFile!.path,
              'size': 2,
              'identifier': 'content://com.android.providers.media/10',
            },
          ];
        }
        if (channelMode == 'oversize') {
          cachedFile = stageFile(
            'cache/file_picker/1733489000011',
            'huge.pdf',
            const [37, 80, 68, 70],
          );
          return [
            <String, dynamic>{
              'name': 'huge.pdf',
              'path': cachedFile!.path,
              'size': PickedFileHelper.maxUploadBytes + 1,
              'identifier': 'content://com.android.providers.media/11',
            },
          ];
        }
        cachedFile = stageFile(
          'cache/file_picker/1733489000012',
          'notes.txt',
          utf8.encode('hello world'),
        );
        return [
          <String, dynamic>{
            'name': 'notes.txt',
            'path': cachedFile!.path,
            'size': cachedFile!.lengthSync(),
            'identifier': 'content://com.android.providers.media/12',
          },
        ];
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(filePickerChannel, null),
      );

      channelMode = 'invalid';
      final invalidOut = await PickedFileHelper.pickBoundedFile(
        testPlatformOverride: TargetPlatform.android,
      );
      expect(seenWithData, isFalse);
      expect(seenAllowedExtensions, PickedFileHelper.supportedUploadExtensions);
      expect(invalidOut.invalidType, isTrue);
      expect(cachedFile!.existsSync(), isFalse);

      channelMode = 'oversize';
      final bigOut = await PickedFileHelper.pickBoundedFile(
        testPlatformOverride: TargetPlatform.android,
      );
      expect(bigOut.tooLarge, isTrue);
      expect(cachedFile!.existsSync(), isFalse);

      channelMode = 'valid';
      final okOut = await PickedFileHelper.pickBoundedFile(
        testPlatformOverride: TargetPlatform.android,
      );
      expect(okOut.hasFile, isTrue);
      expect(okOut.filename, 'notes.txt');
      expect(okOut.mediaType, 'text/plain');
      expect(utf8.decode(okOut.bytes!), 'hello world');
      expect(cachedFile!.existsSync(), isFalse);
      expect(siblingFile.existsSync(), isTrue);

      // Inconsistent stream exceeding maxBytes aborts cleanly at max + 1.
      var cancelled = false;
      late StreamController<List<int>> controller;
      controller = StreamController<List<int>>(
        onCancel: () {
          cancelled = true;
        },
      );
      final streamFuture = PickedFileHelper.readBoundedFileBytes(
        PlatformFile(name: 'lie.txt', size: 10, readStream: controller.stream),
        mediaType: 'text/plain',
        maxBytes: 16,
      );
      controller.add(List<int>.filled(10, 65));
      controller.add(List<int>.filled(10, 66));
      await controller.close();
      final streamOut = await streamFuture;
      expect(streamOut.tooLarge, isTrue);
      expect(cancelled, isTrue);
    });

    testWidgets(
      'TasksScreen supports Board/My tasks/All team filters, search, and leader create validation + submission',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final backend = _TasksFakeBackend();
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
                body: TasksScreen(session: session, workspace: workspace),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // My tasks shows overdue task for leader.
        expect(find.text('OVERDUE & DUE SOON (1)'), findsOneWidget);
        expect(find.text('Wire INA219 current sensor'), findsOneWidget);
        expect(find.byKey(const Key('tasks_create_button')), findsOneWidget);

        // Search filters My tasks cleanly.
        await tester.tap(find.byKey(const Key('tasks_search_toggle')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('tasks_search_field')),
          'nonexistent_query',
        );
        await tester.pumpAndSettle();
        expect(find.text('No matching tasks'), findsOneWidget);

        await tester.tap(find.byKey(const Key('tasks_search_clear')));
        await tester.pumpAndSettle();
        expect(find.text('Wire INA219 current sensor'), findsOneWidget);

        // Board tab shows status filter chips and columns.
        await tester.tap(find.text('Board'));
        await tester.pumpAndSettle();
        expect(find.text('TO DO'), findsOneWidget);
        expect(find.text('IN PROGRESS'), findsOneWidget);
        expect(find.text('DONE'), findsNothing);

        // Empty lanes stay available through their filter without consuming
        // space in the default board view.
        await tester.ensureVisible(find.text('Done (0)'));
        await tester.tap(find.text('Done (0)'));
        await tester.pumpAndSettle();
        expect(find.text('DONE'), findsOneWidget);
        expect(find.text('No tasks in Done.'), findsOneWidget);

        await tester.ensureVisible(find.text('Done (0)'));
        await tester.tap(find.text('Done (0)'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('To do (1)'));
        await tester.tap(find.text('To do (1)'));
        await tester.pumpAndSettle();
        expect(find.text('Draft schema migration'), findsOneWidget);
        expect(find.text('Wire INA219 current sensor'), findsNothing);

        // All team tab supports milestone/priority filtering and reset.
        await tester.tap(find.text('All team'));
        await tester.pumpAndSettle();
        expect(find.text('2 tasks'), findsOneWidget);
        expect(find.text('Team progress'), findsOneWidget);
        expect(find.text('No assigned tasks'), findsNothing);
        expect(find.text('1 overdue'), findsOneWidget);

        await tester.ensureVisible(
          find.byKey(const Key('tasks_filter_priority')),
        );
        await tester.tap(find.byKey(const Key('tasks_filter_priority')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('High').last);
        await tester.pumpAndSettle();
        expect(find.text('Wire INA219 current sensor'), findsOneWidget);
        expect(find.text('Draft schema migration'), findsNothing);

        await tester.ensureVisible(find.byKey(const Key('tasks_filter_clear')));
        await tester.tap(find.byKey(const Key('tasks_filter_clear')));
        await tester.pumpAndSettle();
        expect(find.text('Draft schema migration'), findsOneWidget);

        // Leader creates task: checks inline error then real creation.
        await tester.tap(find.byKey(const Key('tasks_create_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('task_form_submit_button')));
        await tester.pumpAndSettle();
        expect(find.text('Enter a task title.'), findsOneWidget);

        backend.failCreateTask = true;
        await tester.enterText(
          find.byKey(const Key('task_form_title_field')),
          'Calibrate shunt resistor',
        );
        await tester.enterText(
          find.byKey(const Key('task_form_estimate_field')),
          '60',
        );
        await tester.ensureVisible(
          find.byKey(const Key('task_form_submit_button')),
        );
        await tester.tap(find.byKey(const Key('task_form_submit_button')));
        await tester.pumpAndSettle();
        expect(find.text('Could not create task.'), findsOneWidget);

        backend.failCreateTask = false;
        await tester.tap(find.byKey(const Key('task_form_submit_button')));
        await tester.pumpAndSettle();
        expect(backend.lastCreatePayload?['title'], 'Calibrate shunt resistor');
        expect(backend.lastCreatePayload?['estimated_minutes'], 60);
        expect(find.text('Calibrate shunt resistor'), findsOneWidget);
      },
    );

    testWidgets(
      'Non-leader cannot see task create/edit controls and TaskDetailSheet guards checklist duplicates, comments, activity, and attachments',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final tempDir = Directory.systemTemp.createTempSync(
          'gt_m3_tasks_test_',
        );
        addTearDown(() => tempDir.deleteSync(recursive: true));

        File stageCachedFile(String ts, String name, List<int> bytes) {
          final dir = Directory('${tempDir.path}/cache/file_picker/$ts')
            ..createSync(recursive: true);
          return File('${dir.path}/$name')..writeAsBytesSync(bytes);
        }

        var pickerMode = 'oversize';
        File? stagedFile;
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
                stagedFile = stageCachedFile(
                  '1733489000101',
                  'synthetic.exe',
                  const [77, 90],
                );
                return FilePickerResult([
                  PlatformFile(
                    name: 'synthetic.exe',
                    path: stagedFile!.path,
                    size: 2,
                    identifier: 'content://com.android.providers.media.documents/document/doc%3A1',
                  ),
                ]);
              }
              if (pickerMode == 'oversize') {
                stagedFile = stageCachedFile(
                  '1733489000102',
                  'synthetic_large.pdf',
                  const [37, 80, 68, 70],
                );
                return FilePickerResult([
                  PlatformFile(
                    name: 'synthetic_large.pdf',
                    path: stagedFile!.path,
                    size: 20 * 1024 * 1024 + 1,
                    identifier: 'content://com.android.providers.media.documents/document/doc%3A2',
                  ),
                ]);
              }
              stagedFile = stageCachedFile(
                '1733489000103',
                'bench_note.txt',
                utf8.encode('synthetic tx'),
              );
              final data = stagedFile!.readAsBytesSync();
              return FilePickerResult([
                PlatformFile(
                  name: 'bench_note.txt',
                  path: stagedFile!.path,
                  size: data.length,
                  readStream: Stream<List<int>>.fromIterable([data]),
                  identifier: 'content://com.android.providers.media.documents/document/doc%3A3',
                ),
              ]);
            };
        addTearDown(() => PickedFileHelper.debugPickFilesOverride = null);

        final backend = _TasksFakeBackend();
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
                body: TaskDetailSheet(
                  session: session,
                  workspace: workspace,
                  taskId: 'task-1',
                  testPlatformOverride: TargetPlatform.android,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Wire INA219 current sensor'), findsOneWidget);
        expect(find.text('Prototype Sprint 1'), findsOneWidget);

        // Leader edits task metadata & clears due date.
        await tester.tap(find.byKey(const Key('task_detail_edit_button')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('edit_task_title_field')),
          'Wire INA219 & log power',
        );
        await tester.ensureVisible(
          find.byKey(const Key('edit_task_clear_due')),
        );
        await tester.tap(find.byKey(const Key('edit_task_clear_due')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('edit_task_save_button')),
        );
        await tester.tap(find.byKey(const Key('edit_task_save_button')));
        await tester.pumpAndSettle();
        expect(backend.lastPatchPayload?['title'], 'Wire INA219 & log power');
        expect(backend.lastPatchPayload?.containsKey('due_at'), isTrue);
        expect(backend.lastPatchPayload?['due_at'], isNull);
        expect(find.text('Wire INA219 & log power'), findsOneWidget);

        // Leader adds & renames a checklist item, and duplicate toggle is gated.
        await tester.enterText(
          find.byKey(const Key('checklist_add_field')),
          'Verify bus voltage',
        );
        await tester.tap(find.byKey(const Key('checklist_add_button')));
        await tester.pumpAndSettle();
        expect(find.text('Verify bus voltage'), findsOneWidget);

        backend.checklistPatchGate = Completer<void>();
        await tester.tap(find.text('Confirm SDA/SCL pins'));
        await tester.pump();
        await tester.tap(find.text('Confirm SDA/SCL pins'));
        await tester.pump();
        expect(backend.checklistPatchCount, 1);
        backend.checklistPatchGate!.complete();
        backend.checklistPatchGate = null;
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('checklist_edit_chk-1')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('checklist_edit_field_chk-1')),
          'Confirm SDA/SCL wiring',
        );
        await tester.tap(find.byKey(const Key('checklist_edit_save_chk-1')));
        await tester.pumpAndSettle();
        expect(find.text('Confirm SDA/SCL wiring'), findsOneWidget);

        // Post comment in Comments tab.
        await tester.ensureVisible(find.byKey(const Key('task_comment_field')));
        await tester.enterText(
          find.byKey(const Key('task_comment_field')),
          'Logged nominal current draw.',
        );
        await tester.tap(find.byKey(const Key('task_comment_submit')));
        await tester.pumpAndSettle();
        expect(find.text('Logged nominal current draw.'), findsOneWidget);

        // Files tab: oversize & invalid reject + cleanup cache; valid upload & download preview.
        await tester.ensureVisible(find.byKey(const Key('task_tab_files')));
        await tester.tap(find.byKey(const Key('task_tab_files')));
        await tester.pumpAndSettle();
        expect(find.text('sensor_notes.txt'), findsOneWidget);

        pickerMode = 'oversize';
        await tester.ensureVisible(
          find.byKey(const Key('task_upload_attachment_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('task_upload_attachment_button')),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining('exceeds the 20 MiB upload limit'),
          findsOneWidget,
        );
        expect(stagedFile!.existsSync(), isFalse);

        pickerMode = 'invalid';
        await tester.drag(find.byType(ListView), const Offset(0, -160));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('task_upload_attachment_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('task_upload_attachment_button')),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Unsupported file type'), findsOneWidget);
        expect(stagedFile!.existsSync(), isFalse);

        pickerMode = 'valid';
        await tester.ensureVisible(
          find.byKey(const Key('task_upload_attachment_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('task_upload_attachment_button')),
        );
        await tester.pumpAndSettle();
        expect(seenWithData, isFalse);
        expect(seenWithReadStream, isTrue);
        expect(find.text('bench_note.txt'), findsOneWidget);
        expect(stagedFile!.existsSync(), isFalse);

        await tester.ensureVisible(
          find.byKey(const Key('task_attachment_download_att-1')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('task_attachment_download_att-1')),
        );
        await tester.pumpAndSettle();
        expect(backend.downloadCount, 1);
        expect(find.text('Calibrated 3.31V OK'), findsOneWidget);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        // Activity tab renders audit trail.
        await tester.ensureVisible(find.byKey(const Key('task_tab_activity')));
        await tester.tap(find.byKey(const Key('task_tab_activity')));
        await tester.pumpAndSettle();
        expect(find.textContaining('Updated: title'), findsOneWidget);

        // Switch to non-leader member -> hide create/edit controls cleanly.
        backend.currentUserId = 'u-member';
        backend.currentUserName = 'Teammate One';
        backend.currentUserEmail = 'member@university.example';
        final memberSession = _buildSession(backend);
        await memberSession.signIn(
          email: 'member@university.example',
          password: 'valid_long_passphrase_2026',
        );
        final memberWorkspace = WorkspaceController(memberSession);
        await memberWorkspace.ensureLoaded();
        addTearDown(() {
          memberWorkspace.dispose();
          memberSession.dispose();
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
                body: TaskDetailSheet(
                  session: memberSession,
                  workspace: memberWorkspace,
                  taskId: 'task-1',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('task_detail_edit_button')), findsNothing);
        expect(find.byKey(const Key('checklist_add_field')), findsNothing);
        expect(find.byKey(const Key('checklist_edit_chk-1')), findsNothing);
      },
    );

    testWidgets(
      'TaskFormSheet opens showDatePicker safely when task due date is outside default [-30d, +365d] bounds',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final backend = _TasksFakeBackend();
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

        final now = DateTime.now().toUtc();
        for (final entry in [
          (id: 'task-old-due', dueAt: now.subtract(const Duration(days: 90))),
          (
            id: 'task-far-future-due',
            dueAt: now.add(const Duration(days: 500)),
          ),
        ]) {
          final existing = TaskItem(
            id: entry.id,
            teamId: 'team-1',
            title: 'Boundary task ${entry.id}',
            description: null,
            status: TaskStatus.todo,
            priority: TaskPriority.medium,
            createdBy: 'u-leader',
            assigneeId: 'u-leader',
            updatedBy: 'u-leader',
            completedBy: null,
            dueAt: entry.dueAt,
            estimatedMinutes: 30,
            milestoneId: null,
            parentTaskId: null,
            completedAt: null,
            createdAt: now.subtract(const Duration(days: 100)),
            updatedAt: now.subtract(const Duration(days: 100)),
          );

          await tester.pumpWidget(
            MediaQuery(
              data: const MediaQueryData(
                size: Size(412, 915),
                disableAnimations: true,
              ),
              child: MaterialApp(
                key: ValueKey(entry.id),
                theme: GtTheme.light(),
                home: Scaffold(
                  body: SingleChildScrollView(
                    child: TaskFormSheet(
                      session: session,
                      workspace: workspace,
                      existingTask: existing,
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.ensureVisible(
            find.byKey(const Key('edit_task_due_button')),
          );
          await tester.tap(find.byKey(const Key('edit_task_due_button')));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(find.byType(DatePickerDialog), findsOneWidget);

          await tester.tap(
            find.descendant(
              of: find.byType(DatePickerDialog),
              matching: find.text('Cancel'),
            ),
          );
          await tester.pumpAndSettle();
        }
      },
    );

    testWidgets(
      'TasksScreen renders My tasks, Board, and All team without overflow at 360x800 and 412x915 with scannable ownership and undo flow',
      (tester) async {
        final backend = _TasksFakeBackend();
        backend.tasks[0]['title'] = 'Calibrate INA219 current & shunt voltage telemetry across dual ESP32 nodes';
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
                  body: TasksScreen(session: session, workspace: workspace),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          expect(find.byType(GtScreenTrackBackdrop), findsOneWidget);
          expect(find.byType(GtCanvasBackdrop), findsOneWidget);
          expect(find.byType(GtProgressRing), findsOneWidget);
          expect(find.text('Prototype Sprint 1'), findsWidgets);
          expect(find.text('OVERDUE'), findsWidgets);
          final titleBottom = tester
              .getBottomLeft(
                find.text(
                  'Calibrate INA219 current & shunt voltage telemetry across dual ESP32 nodes',
                ),
              )
              .dy;
          expect(
            tester.getTopLeft(find.text('OVERDUE')).dy,
            greaterThanOrEqualTo(titleBottom),
          );
          expect(
            tester.getTopLeft(find.byIcon(Icons.event_outlined).first).dy,
            greaterThanOrEqualTo(titleBottom),
          );

          await tester.tap(find.text('Board'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(
            find.byKey(const Key('tasks_board_filter_wrap')),
            findsOneWidget,
          );
          for (final chipText in const [
            'All (2)',
            'To do (1)',
            'In progress (1)',
            'Done (0)',
          ]) {
            final chipRect = tester.getRect(find.text(chipText));
            expect(chipRect.left, greaterThanOrEqualTo(0));
            expect(
              chipRect.right,
              lessThanOrEqualTo(size.width),
              reason: '$chipText should fit within $size',
            );
          }
          expect(find.text('Team Lead'), findsWidgets);
          expect(find.text('Teammate One'), findsWidgets);

          await tester.tap(find.text('All team'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('2 tasks'), findsOneWidget);
          expect(find.text('Team progress'), findsOneWidget);
          expect(find.text('No assigned tasks'), findsNothing);
          expect(
            tester.getTopLeft(find.byKey(const Key('tasks_filter_status'))).dy,
            closeTo(
              tester
                  .getTopLeft(find.byKey(const Key('tasks_filter_milestone')))
                  .dy,
              1.0,
            ),
          );

          await tester.tap(find.text('My tasks'));
          await tester.pumpAndSettle();
          expect(
            find.text(
              'Calibrate INA219 current & shunt voltage telemetry across dual ESP32 nodes',
            ),
            findsOneWidget,
          );
          expect(find.byKey(const Key('tasks_sparse_art')), findsOneWidget);
          expect(find.text('Team progress'), findsNothing);
        }

        // Verify completion + Undo still work cleanly after layout pass.
        await tester.tap(
          find.bySemanticsLabel(
            'Mark done: Calibrate INA219 current & shunt voltage telemetry across dual ESP32 nodes',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Undo'), findsOneWidget);
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(find.text('Undo'), findsNothing);

        tester.view.reset();
      },
    );

    testWidgets(
      'Empty My Tasks shows one concise empty state without a duplicate summary',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final backend = _TasksFakeBackend();
        for (final task in backend.tasks) {
          task['assignee_id'] = 'u-member';
        }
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
          MaterialApp(
            theme: GtTheme.light(),
            home: Scaffold(
              body: TasksScreen(session: session, workspace: workspace),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('No assigned tasks'), findsOneWidget);
        expect(find.text('Team progress'), findsNothing);
        final emptyCard = tester.getRect(
          find.byKey(const Key('tasks_empty_card')),
        );
        final tabs = tester.getRect(find.byKey(const Key('tasks_empty_tabs')));
        final viewport = tester.getRect(
          find.byKey(const Key('tasks_empty_viewport')),
        );
        expect(emptyCard.height, greaterThan(350));
        expect(emptyCard.top - tabs.bottom, lessThan(28));
        expect(viewport.bottom - emptyCard.bottom, inInclusiveRange(0, 60));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'TaskFormSheet fits and scrolls cleanly on 360x640 with Android keyboard insets and validates estimate & cancel',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final backend = _TasksFakeBackend();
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
              size: Size(360, 640),
              viewInsets: EdgeInsets.only(bottom: 260),
              disableAnimations: true,
            ),
            child: MaterialApp(
              theme: GtTheme.light(),
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: FilledButton(
                      onPressed: () {
                        showModalBottomSheet<bool>(
                          context: context,
                          isScrollControlled: true,
                          backgroundColor: Colors.white,
                          builder: (_) => TaskFormSheet(
                            session: session,
                            workspace: workspace,
                          ),
                        );
                      },
                      child: const Text('Open create'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open create'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Create team task'), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('task_form_title_field')),
          'Test keyboard layout',
        );
        await tester.ensureVisible(
          find.byKey(const Key('task_form_estimate_field')),
        );
        await tester.enterText(
          find.byKey(const Key('task_form_estimate_field')),
          '0',
        );
        await tester.tap(find.byKey(const Key('task_form_submit_button')));
        await tester.pumpAndSettle();
        expect(
          find.text('Estimate must be between 1 and 525600 minutes.'),
          findsOneWidget,
        );
        expect(backend.lastCreatePayload, isNull);

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.text('Create team task'), findsNothing);
      },
    );

    testWidgets(
      'Sparse single-task list renders GtCanvasBackdrop without overflow at 412x915',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final backend = _TasksFakeBackend();
        backend.tasks.removeWhere((t) => t['id'] == 'task-2');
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
                body: TasksScreen(session: session, workspace: workspace),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(GtCanvasBackdrop), findsOneWidget);
        expect(find.byType(GtScreenTrackBackdrop), findsOneWidget);
        expect(find.text('Wire INA219 current sensor'), findsOneWidget);
      },
    );
  });
}
