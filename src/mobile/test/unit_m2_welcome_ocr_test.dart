import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gradtrack_mobile/app.dart';
import 'package:gradtrack_mobile/core/config/app_config.dart';
import 'package:gradtrack_mobile/core/network/api_client.dart';
import 'package:gradtrack_mobile/core/network/api_error.dart';
import 'package:gradtrack_mobile/core/storage/preferences_storage.dart';
import 'package:gradtrack_mobile/core/storage/token_storage.dart';
import 'package:gradtrack_mobile/data/models/auth_models.dart';
import 'package:gradtrack_mobile/data/repositories/auth_repository.dart';
import 'package:gradtrack_mobile/state/session_controller.dart';
import 'package:gradtrack_mobile/state/workspace_controller.dart';
import 'package:gradtrack_mobile/ui/screens/auth_screen.dart';
import 'package:gradtrack_mobile/ui/screens/id_scan_screen.dart';
import 'package:gradtrack_mobile/ui/screens/team_setup_screen.dart';
import 'package:gradtrack_mobile/ui/screens/welcome_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _M2FakeBackend {
  int scanCount = 0;
  int registerCount = 0;
  int profilePatchCount = 0;
  int scanStatus = 200;
  Map<String, dynamic> scanResponse = {
    'suggested_full_name': 'Student One',
    'suggested_student_number': '000000001',
    'full_name_confidence': 0.88,
    'student_number_confidence': 0.84,
    'manual_entry_required': false,
    'message': 'Review suggested name and student ID before registering.',
  };
  String? lastScanContentTypeHeader;
  String? lastScanBodyText;
  Map<String, dynamic>? lastRegisterBody;

  http.Client createClient() {
    return MockClient((request) async {
      final path = request.url.path;

      if (path == '/auth/university-id/scan' && request.method == 'POST') {
        scanCount++;
        lastScanContentTypeHeader = request.headers['content-type'];
        lastScanBodyText = latin1.decode(request.bodyBytes);
        if (scanStatus >= 400) {
          return http.Response(
            jsonEncode({'detail': scanResponse['detail'] ?? 'Scan failed.'}),
            scanStatus,
          );
        }
        return http.Response(jsonEncode(scanResponse), 200);
      }

      if (path == '/auth/register' && request.method == 'POST') {
        registerCount++;
        lastRegisterBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'id': 'u-new',
            'email': lastRegisterBody!['email'],
            'display_name': lastRegisterBody!['display_name'],
            'student_number': lastRegisterBody!['student_number'],
            'system_role': 'student',
            'has_avatar': false,
          }),
          201,
        );
      }

      if (path == '/auth/login' && request.method == 'POST') {
        return http.Response(
          jsonEncode({
            'access_token': 'tok-new',
            'token_type': 'Bearer',
            'expires_in': 900,
          }),
          200,
        );
      }

      if (path == '/auth/me' && request.method == 'GET') {
        return http.Response(
          jsonEncode({
            'id': 'u-new',
            'email':
                lastRegisterBody?['email'] ?? 'student.one@university.example',
            'display_name': lastRegisterBody?['display_name'] ?? 'Student One',
            'student_number': lastRegisterBody?['student_number'],
            'system_role': 'student',
            'has_avatar': false,
          }),
          200,
        );
      }

      if (path == '/auth/me' && request.method == 'PATCH') {
        profilePatchCount++;
        return http.Response('{}', 200);
      }

      if (path == '/teams') {
        return http.Response('[]', 200);
      }

      return http.Response('{"detail":"Not found"}', 404);
    });
  }
}

Future<void> _pumpThroughFileIo(
  WidgetTester tester, {
  required bool Function() isDone,
}) async {
  for (var i = 0; i < 60; i++) {
    await tester.pump();
    if (isDone()) break;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
  await tester.pumpAndSettle();
}

SessionController _buildSession(
  _M2FakeBackend backend, {
  MemoryTokenStorage? tokenStorage,
  PreferencesStorage? preferencesStorage,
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
    preferencesStorage:
        preferencesStorage ??
        MemoryPreferencesStorage(onboardingCompleted: true),
    apiClient: client,
  );
  return session;
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  group('Unit M2 OCR model & repository contracts', () {
    test('UniversityIdOcrResult.fromJson parses valid & partial payloads', () {
      final full = UniversityIdOcrResult.fromJson({
        'suggested_full_name': '  Student Two  ',
        'suggested_student_number': ' 000000002 ',
        'full_name_confidence': 0.91,
        'student_number_confidence': 0.87,
        'manual_entry_required': false,
        'message': 'Review suggestions before saving.',
      });
      expect(full.suggestedFullName, 'Student Two');
      expect(full.suggestedStudentNumber, '000000002');
      expect(full.fullNameConfidence, 0.91);
      expect(full.studentNumberConfidence, 0.87);
      expect(full.manualEntryRequired, isFalse);
      expect(full.hasAnySuggestion, isTrue);

      final empty = UniversityIdOcrResult.fromJson({
        'suggested_full_name': '   ',
        'suggested_student_number': null,
        'full_name_confidence': null,
        'student_number_confidence': null,
        'manual_entry_required': true,
        'message': 'Could not read card.',
      });
      expect(empty.suggestedFullName, isNull);
      expect(empty.suggestedStudentNumber, isNull);
      expect(empty.hasAnySuggestion, isFalse);
      expect(empty.manualEntryRequired, isTrue);
    });

    test('AuthRepository maps supported OCR MIME types accurately', () {
      expect(AuthRepository.ocrMediaTypeForExtension('jpg'), 'image/jpeg');
      expect(AuthRepository.ocrMediaTypeForExtension('JPEG'), 'image/jpeg');
      expect(AuthRepository.ocrMediaTypeForExtension('card.png'), 'image/png');
      expect(AuthRepository.ocrMediaTypeForExtension('id.webp'), 'image/webp');
      expect(AuthRepository.ocrMediaTypeForExtension('gif'), isNull);
      expect(AuthRepository.ocrMediaTypeForExtension('pdf'), isNull);
      expect(AuthRepository.ocrMediaTypeForExtension(null), isNull);
    });

    test('AuthRepository.scanUniversityId sends multipart field "image" with explicit media type and handles OCR status errors', () async {
      final backend = _M2FakeBackend();
      var unauthorizedCalls = 0;
      final client = ApiClient(
        baseUrl: 'http://127.0.0.1:8000',
        httpClient: backend.createClient(),
        onUnauthorized: () async {
          unauthorizedCalls++;
        },
      );
      final repo = AuthRepository(client);

      final res = await repo.scanUniversityId(
        filename: 'university_id.webp',
        bytes: const [82, 73, 70, 70],
        contentType: 'image/webp',
      );
      expect(res.suggestedFullName, 'Student One');
      expect(res.suggestedStudentNumber, '000000001');
      expect(backend.scanCount, 1);
      expect(
        backend.lastScanBodyText!.toLowerCase(),
        contains('name="image"; filename="university_id.webp"'),
      );
      expect(
        backend.lastScanBodyText!.toLowerCase(),
        contains('content-type: image/webp'),
      );
      expect(unauthorizedCalls, 0);
    });

    test('readBoundedOcrBytes rejects oversized file before consuming stream and aborts inconsistent oversize stream at max + 1', () async {
      var oversizedStreamListened = false;
      final oversizedController = StreamController<List<int>>(
        onListen: () {
          oversizedStreamListened = true;
        },
      );
      addTearDown(() {
        if (oversizedController.hasListener && !oversizedController.isClosed) {
          return oversizedController.close();
        }
        return null;
      });

      final oversizedByMetadata = PlatformFile(
        name: 'synthetic_card.png',
        size: AuthRepository.maxOcrUploadBytes + 1,
        readStream: oversizedController.stream,
      );
      final metadataReject = await IdScanScreen.readBoundedOcrBytes(
        oversizedByMetadata,
      );
      expect(metadataReject.tooLarge, isTrue);
      expect(metadataReject.bytes, isNull);
      expect(oversizedStreamListened, isFalse);

      // Inconsistent metadata claims 100 bytes while stream emits > 5 MiB.
      var cancelledAtOversize = false;
      var chunksEmitted = 0;
      late final StreamController<List<int>> lyingController;
      lyingController = StreamController<List<int>>(
        onListen: () {
          unawaited(() async {
            final oneMibChunk = Uint8List(1024 * 1024);
            for (var i = 0; i < 10; i++) {
              if (cancelledAtOversize || lyingController.isClosed) break;
              chunksEmitted++;
              lyingController.add(oneMibChunk);
              await Future<void>.delayed(Duration.zero);
            }
            if (!lyingController.isClosed) {
              await lyingController.close();
            }
          }());
        },
        onCancel: () {
          cancelledAtOversize = true;
        },
      );
      addTearDown(() {
        if (lyingController.hasListener && !lyingController.isClosed) {
          return lyingController.close();
        }
        return null;
      });

      final inconsistentFile = PlatformFile(
        name: 'synthetic_card.png',
        size: 100,
        readStream: lyingController.stream,
      );
      final streamReject = await IdScanScreen.readBoundedOcrBytes(
        inconsistentFile,
      );
      expect(streamReject.tooLarge, isTrue);
      expect(streamReject.bytes, isNull);
      expect(cancelledAtOversize, isTrue);
      expect(chunksEmitted, lessThanOrEqualTo(6));

      // Valid bounded stream completes cleanly within the limit.
      final validController = StreamController<List<int>>();
      final validFile = PlatformFile(
        name: 'synthetic_card.png',
        size: 8,
        readStream: validController.stream,
      );
      final future = IdScanScreen.readBoundedOcrBytes(validFile);
      validController.add(const [137, 80, 78, 71]);
      validController.add(const [13, 10, 26, 10]);
      await validController.close();
      final validResult = await future;
      expect(validResult.tooLarge, isFalse);
      expect(validResult.unreadable, isFalse);
      expect(validResult.bytes, const [137, 80, 78, 71, 13, 10, 26, 10]);
    });

    test('cleanupPickedCacheFile removes Android/iOS plugin cache copies with mobile provenance and never deletes desktop originals matching Android path shapes', () {
      final tempDir = Directory.systemTemp.createTempSync(
        'gt_m2_cleanup_unit_',
      );
      addTearDown(() => tempDir.deleteSync(recursive: true));

      // 1. Desktop runtime (host default AND explicit Windows/macOS/Linux)
      // never deletes a file even when its path matches .../file_picker/<digits>/<name>.
      final desktopLikeDir = Directory(
        '${tempDir.path}/cache/file_picker/1733489012000',
      )..createSync(recursive: true);
      final desktopLikeFile = File(
        '${desktopLikeDir.path}/synthetic_desktop.png',
      )..writeAsBytesSync(const [1, 2, 3, 4]);
      final desktopPicked = PlatformFile(
        name: 'synthetic_desktop.png',
        path: desktopLikeFile.path,
        size: 4,
        identifier: 'content://com.example.mock/doc/99',
      );
      expect(IdScanScreen.cleanupPickedCacheFile(desktopPicked), isFalse);
      expect(desktopLikeFile.existsSync(), isTrue);
      for (final desktopPlatform in [
        TargetPlatform.windows,
        TargetPlatform.macOS,
        TargetPlatform.linux,
      ]) {
        expect(
          IdScanScreen.cleanupPickedCacheFile(
            desktopPicked,
            testPlatformOverride: desktopPlatform,
          ),
          isFalse,
        );
        expect(desktopLikeFile.existsSync(), isTrue);
      }

      // 2. Android runtime without mobile picker provenance preserves file.
      final noProvenancePicked = PlatformFile(
        name: 'synthetic_desktop.png',
        path: desktopLikeFile.path,
        size: 4,
      );
      expect(
        IdScanScreen.cleanupPickedCacheFile(
          noProvenancePicked,
          testPlatformOverride: TargetPlatform.android,
        ),
        isFalse,
      );
      expect(desktopLikeFile.existsSync(), isTrue);

      // 3. Android runtime + mobile provenance deletes only its cached file
      // and empty timestamp dir, preserving sibling cache and originals.
      final cachedDir = Directory(
        '${tempDir.path}/cache/file_picker/1733489012345',
      )..createSync(recursive: true);
      final cachedFile = File('${cachedDir.path}/synthetic_card.png')
        ..writeAsBytesSync(const [1, 2, 3, 4]);
      final siblingDir = Directory(
        '${tempDir.path}/cache/file_picker/1733489099999',
      )..createSync(recursive: true);
      final siblingFile = File('${siblingDir.path}/other_attachment.pdf')
        ..writeAsBytesSync(const [5, 6, 7, 8]);
      final originalDir = Directory('${tempDir.path}/user_originals')
        ..createSync(recursive: true);
      final originalFile = File('${originalDir.path}/synthetic_original.png')
        ..writeAsBytesSync(const [9, 10, 11, 12]);

      expect(
        IdScanScreen.cleanupPickedCacheFile(
          PlatformFile(
            name: 'synthetic_card.png',
            path: cachedFile.path,
            size: 4,
            identifier: 'content://com.android.providers.media.documents/document/image%3A101',
          ),
          testPlatformOverride: TargetPlatform.android,
        ),
        isTrue,
      );
      expect(cachedFile.existsSync(), isFalse);
      expect(cachedDir.existsSync(), isFalse);
      expect(siblingFile.existsSync(), isTrue);

      expect(
        IdScanScreen.cleanupPickedCacheFile(
          PlatformFile(
            name: 'synthetic_original.png',
            path: originalFile.path,
            size: 4,
            identifier: 'content://com.android.providers.media.documents/document/image%3A102',
          ),
          testPlatformOverride: TargetPlatform.android,
        ),
        isFalse,
      );
      expect(originalFile.existsSync(), isTrue);

      // 4. iOS runtime removes only its single file:// copy inside systemTemp.
      final iosTempFile = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}gt_ios_synthetic_${DateTime.now().microsecondsSinceEpoch}.png',
      )..writeAsBytesSync(const [1, 2, 3, 4]);
      final iosSiblingTempFile = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}gt_ios_keep_${DateTime.now().microsecondsSinceEpoch}.pdf',
      )..writeAsBytesSync(const [5, 6, 7, 8]);
      addTearDown(() {
        if (iosTempFile.existsSync()) iosTempFile.deleteSync();
        if (iosSiblingTempFile.existsSync()) iosSiblingTempFile.deleteSync();
      });

      expect(
        IdScanScreen.cleanupPickedCacheFile(
          PlatformFile(
            name: iosTempFile.uri.pathSegments.last,
            path: iosTempFile.path,
            size: 4,
            identifier: iosTempFile.uri.toString(),
          ),
          testPlatformOverride: TargetPlatform.iOS,
        ),
        isTrue,
      );
      expect(iosTempFile.existsSync(), isFalse);
      expect(iosSiblingTempFile.existsSync(), isTrue);

      // Missing file:// provenance or file outside systemTemp is preserved on iOS.
      expect(
        IdScanScreen.cleanupPickedCacheFile(
          PlatformFile(
            name: 'synthetic_original.png',
            path: originalFile.path,
            size: 4,
            identifier: originalFile.uri.toString(),
          ),
          testPlatformOverride: TargetPlatform.iOS,
        ),
        isFalse,
      );
      expect(originalFile.existsSync(), isTrue);
    });

    test(
      'AuthRepository.scanUniversityId maps status exceptions cleanly',
      () async {
        final backend = _M2FakeBackend();
        final client = ApiClient(
          baseUrl: 'http://127.0.0.1:8000',
          httpClient: backend.createClient(),
          onUnauthorized: () async {},
        );
        final repo = AuthRepository(client);

        for (final entry in <int, String>{
          413: 'The image exceeds the 5 MiB limit.',
          415: 'Use a JPEG, PNG, or WebP image.',
          422: 'The image could not be decoded.',
          503: 'Local OCR is unavailable.',
          504: 'OCR took too long.',
        }.entries) {
          backend.scanStatus = entry.key;
          backend.scanResponse = {'detail': entry.value};
          await expectLater(
            () => repo.scanUniversityId(
              filename: 'university_id.png',
              bytes: const [137, 80, 78, 71],
              contentType: 'image/png',
            ),
            throwsA(
              isA<ApiException>()
                  .having((e) => e.statusCode, 'statusCode', entry.key)
                  .having((e) => e.message, 'message', entry.value),
            ),
          );
        }
      },
    );
  });

  group('Unit M2 Welcome entry & OCR assisted registration flows', () {
    const filePickerChannel = MethodChannel(
      'miguelruivo.flutter.plugins.filepicker',
    );

    testWidgets(
      'proceedFromSplash, completed onboarding, and cold start route to WelcomeScreen while signOut preserves AuthScreen',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final backend = _M2FakeBackend();
        final incompleteSession = _buildSession(
          backend,
          preferencesStorage: MemoryPreferencesStorage(
            onboardingCompleted: false,
          ),
        );
        addTearDown(incompleteSession.dispose);
        await incompleteSession.bootstrap(navigateWhenDone: false);
        expect(incompleteSession.phase, SessionPhase.splash);
        incompleteSession.proceedFromSplash();
        expect(incompleteSession.phase, SessionPhase.onboarding);

        final session = _buildSession(backend);
        await session.bootstrap(navigateWhenDone: false);
        expect(session.phase, SessionPhase.splash);
        session.proceedFromSplash();
        expect(session.phase, SessionPhase.welcome);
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

        expect(find.byType(WelcomeScreen), findsOneWidget);
        await session.completeOnboarding();
        await tester.pumpAndSettle();
        expect(session.phase, SessionPhase.welcome);

        expect(find.byType(WelcomeScreen), findsOneWidget);
        expect(find.textContaining('from start to finish'), findsOneWidget);
        expect(find.textContaining('Google'), findsNothing);
        expect(find.textContaining('OTP'), findsNothing);

        // 1. Get started -> Create account mode on AuthScreen.
        await tester.tap(find.byKey(const Key('welcome_get_started_button')));
        await tester.pumpAndSettle();

        expect(find.byType(AuthScreen), findsOneWidget);
        expect(find.text('Create your student workspace.'), findsOneWidget);
        expect(find.byKey(const Key('auth_scan_id_button')), findsOneWidget);
        expect(
          tester
              .widget<TextField>(
                find.descendant(
                  of: find.byKey(const Key('auth_name_field')),
                  matching: find.byType(TextField),
                ),
              )
              .decoration
              ?.hintText,
          'Your full name',
        );
        expect(
          tester
              .widget<TextField>(
                find.descendant(
                  of: find.byKey(const Key('auth_student_number_field')),
                  matching: find.byType(TextField),
                ),
              )
              .decoration
              ?.hintText,
          'University student ID',
        );
        expect(
          tester
              .widget<TextField>(
                find.descendant(
                  of: find.byKey(const Key('auth_password_field')),
                  matching: find.byType(TextField),
                ),
              )
              .decoration
              ?.hintText,
          'Unique 8-character password',
        );
        expect(
          find.text('Use your university email and an 8-character password.'),
          findsNothing,
        );
        expect(find.textContaining('Server:'), findsNothing);
        expect(find.textContaining('16–128'), findsNothing);
        expect(find.text('Optional university ID scan'), findsOneWidget);
        expect(
          find.text(
            'English name and ID suggestions. Review before saving; image not stored.',
          ),
          findsOneWidget,
        );

        // 2. Back to Welcome -> I already have an account -> Sign in mode.
        await tester.tap(find.byKey(const Key('auth_open_welcome_button')));
        await tester.pumpAndSettle();
        expect(find.byType(WelcomeScreen), findsOneWidget);

        await tester.tap(find.byKey(const Key('welcome_sign_in_button')));
        await tester.pumpAndSettle();
        expect(find.text('Welcome back.'), findsOneWidget);

        // 3. Explicit sign-out preserves AuthScreen (SessionPhase.unauthenticated).
        await session.signOut();
        await tester.pumpAndSettle();
        expect(session.phase, SessionPhase.unauthenticated);
        expect(find.byType(AuthScreen), findsOneWidget);

        // 4. Cold start with onboarding complete and no token routes to WelcomeScreen.
        await session.bootstrap();
        await tester.pumpAndSettle();
        expect(session.phase, SessionPhase.welcome);
        expect(find.byType(WelcomeScreen), findsOneWidget);
      },
    );

    testWidgets(
      'Valid OCR suggestion uses bounded stream, allows editing before registration, never auto-submits or retains photo bytes',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        SharedPreferences.setMockInitialValues(<String, Object>{
          'gradtrack_onboarding_completed': true,
        });
        final prefs = SharedPreferencesStorage();
        final tokenStorage = MemoryTokenStorage();
        final tempDir = Directory.systemTemp.createTempSync('gt_m2_ocr_test_');
        addTearDown(() => tempDir.deleteSync(recursive: true));
        final cachedDir = Directory(
          '${tempDir.path}/cache/file_picker/1733489012345',
        )..createSync(recursive: true);
        final syntheticPng = File('${cachedDir.path}/synthetic_card.png');
        syntheticPng.writeAsBytesSync(const [137, 80, 78, 71, 13, 10, 26, 10]);
        final unrelatedDir = Directory(
          '${tempDir.path}/cache/file_picker/1733489099999',
        )..createSync(recursive: true);
        final unrelatedCached = File(
          '${unrelatedDir.path}/unrelated_attachment.pdf',
        )..writeAsBytesSync(const [37, 80, 68, 70]);

        MethodCall? lastPickCall;
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(filePickerChannel, (call) async {
          lastPickCall = call;
          return [
            <String, dynamic>{
              'name': 'synthetic_card.png',
              'path': syntheticPng.path,
              'size': syntheticPng.lengthSync(),
            },
          ];
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(filePickerChannel, null),
        );

        final backend = _M2FakeBackend();
        final session = _buildSession(
          backend,
          tokenStorage: tokenStorage,
          preferencesStorage: prefs,
        );
        await session.bootstrap();
        expect(session.phase, SessionPhase.welcome);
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

        await tester.tap(find.byKey(const Key('welcome_get_started_button')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('auth_scan_id_button')));
        await tester.pumpAndSettle();
        expect(find.byType(IdScanScreen), findsOneWidget);
        expect(find.text('Reads two English fields only'), findsOneWidget);

        // Scan image -> Review step using stream-based picker mode (withData: false).
        await tester.tap(find.byKey(const Key('id_scan_choose_image_button')));
        await _pumpThroughFileIo(tester, isDone: () => backend.scanCount == 1);

        expect((lastPickCall?.arguments as Map?)?['withData'], isFalse);
        expect(backend.scanCount, 1);
        // Running on desktop host runtime preserves local paths even when
        // shaped like .../file_picker/<digits>/<name>.
        expect(syntheticPng.existsSync(), isTrue);
        expect(unrelatedCached.existsSync(), isTrue);
        expect(find.byKey(const Key('ocr_review_notice')), findsOneWidget);
        expect(find.text('Student One'), findsOneWidget);
        expect(find.text('000000001'), findsOneWidget);
        // Never transmit raw device file name or path.
        expect(backend.lastScanBodyText, isNot(contains('synthetic_card')));
        expect(backend.lastScanBodyText, isNot(contains(tempDir.path)));
        expect(backend.lastScanBodyText, contains('university_id.png'));

        // User edits both suggested fields before confirming.
        await tester.enterText(
          find.byKey(const Key('ocr_review_name_field')),
          'Student Two',
        );
        await tester.enterText(
          find.byKey(const Key('ocr_review_student_id_field')),
          '000000002',
        );
        await tester.tap(find.byKey(const Key('ocr_confirm_button')));
        await tester.pumpAndSettle();

        // Returned to AuthScreen registration form; NOT auto-submitted or saved.
        expect(find.byType(AuthScreen), findsOneWidget);
        expect(backend.registerCount, 0);
        expect(backend.profilePatchCount, 0);
        expect(session.isAuthenticated, isFalse);
        expect(
          find.byKey(const Key('auth_ocr_suggestion_banner')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<TextFormField>(find.byKey(const Key('auth_name_field')))
              .controller!
              .text,
          'Student Two',
        );
        expect(
          tester
              .widget<TextFormField>(
                find.byKey(const Key('auth_student_number_field')),
              )
              .controller!
              .text,
          '000000002',
        );

        // Verify no image bytes or OCR values were retained in SharedPreferences.
        final sp = await SharedPreferences.getInstance();
        expect(sp.getKeys(), {'gradtrack_onboarding_completed'});

        // Complete manual registration after review.
        await tester.enterText(
          find.byKey(const Key('auth_email_field')),
          'student.two@university.example',
        );
        await tester.enterText(
          find.byKey(const Key('auth_password_field')),
          'short7!',
        );
        await tester.ensureVisible(find.byKey(const Key('auth_submit_button')));
        await tester.tap(find.byKey(const Key('auth_submit_button')));
        await tester.pumpAndSettle();

        expect(find.textContaining('Use exactly 8 characters'), findsOneWidget);
        expect(backend.registerCount, 0);

        await tester.enterText(
          find.byKey(const Key('auth_password_field')),
          '🔐abc1234',
        );
        await tester.tap(find.byKey(const Key('auth_submit_button')));
        await tester.pumpAndSettle();

        expect(backend.registerCount, 1);
        expect(backend.lastRegisterBody?['display_name'], 'Student Two');
        expect(backend.lastRegisterBody?['student_number'], '000000002');
        expect(find.byType(TeamSetupScreen), findsOneWidget);
      },
    );

    testWidgets(
      'OCR falls back cleanly with fixed safe error messages on cancellation, plugin error, oversize/invalid file, partial result, and API 503/504/413/415/422/500 errors',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final tempDir = Directory.systemTemp.createTempSync('gt_m2_err_test_');
        addTearDown(() => tempDir.deleteSync(recursive: true));
        final siblingDir = Directory(
          '${tempDir.path}/cache/file_picker/1733489099999',
        )..createSync(recursive: true);
        final siblingCached = File('${siblingDir.path}/keep_attachment.pdf')
          ..writeAsBytesSync(const [37, 80, 68, 70]);

        File stageCachedFile(String timestamp, String name, List<int> bytes) {
          final dir = Directory('${tempDir.path}/cache/file_picker/$timestamp')
            ..createSync(recursive: true);
          return File('${dir.path}/$name')..writeAsBytesSync(bytes);
        }

        File? activeCachedFile;
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        var pickerMode = 'cancel';
        var validAttempt = 0;
        messenger.setMockMethodCallHandler(filePickerChannel, (call) async {
          switch (pickerMode) {
            case 'cancel':
              return null;
            case 'throw':
              throw PlatformException(
                code: 'picker_err',
                message: 'synthetic_picker_error',
              );
            case 'invalid_ext':
              activeCachedFile = stageCachedFile(
                '1733489000001',
                'synthetic_bad.gif',
                const [71, 73, 70, 56],
              );
              return [
                <String, dynamic>{
                  'name': 'synthetic_bad.gif',
                  'path': activeCachedFile!.path,
                  'size': 4,
                  'identifier': 'content://com.android.providers.media.documents/document/image%3A201',
                },
              ];
            case 'oversize':
              // Stage a real cached copy alongside reported size > 5 MiB to
              // verify both stream-skip rejection and cache deletion.
              activeCachedFile = stageCachedFile(
                '1733489000002',
                'synthetic_huge.jpg',
                const [255, 216, 255, 224],
              );
              return [
                <String, dynamic>{
                  'name': 'synthetic_huge.jpg',
                  'path': activeCachedFile!.path,
                  'size': AuthRepository.maxOcrUploadBytes + 1,
                  'identifier': 'content://com.android.providers.media.documents/document/image%3A202',
                },
              ];
            case 'read_error':
              activeCachedFile = stageCachedFile(
                '1733489000003',
                'synthetic_empty.png',
                const [],
              );
              return [
                <String, dynamic>{
                  'name': 'synthetic_empty.png',
                  'path': activeCachedFile!.path,
                  'size': 0,
                  'identifier': 'content://com.android.providers.media.documents/document/image%3A203',
                },
              ];
            default:
              validAttempt++;
              activeCachedFile = stageCachedFile(
                '173348900100$validAttempt',
                'synthetic_card.jpg',
                const [255, 216, 255, 224],
              );
              return [
                <String, dynamic>{
                  'name': 'synthetic_card.jpg',
                  'path': activeCachedFile!.path,
                  'size': activeCachedFile!.lengthSync(),
                  'identifier': 'content://com.android.providers.media.documents/document/image%3A204',
                },
              ];
          }
        });
        addTearDown(
          () => messenger.setMockMethodCallHandler(filePickerChannel, null),
        );

        final backend = _M2FakeBackend();
        final session = _buildSession(backend);
        addTearDown(session.dispose);

        OcrPrefillSelection? returnedSelection;
        var hostPopped = false;
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(412, 915),
              disableAnimations: true,
            ),
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    key: const Key('test_open_android_scan'),
                    onPressed: () async {
                      returnedSelection = await Navigator.of(context)
                          .push<OcrPrefillSelection>(
                            MaterialPageRoute<OcrPrefillSelection>(
                              builder: (_) => IdScanScreen(
                                authRepository: session.authRepository,
                                testPlatformOverride: TargetPlatform.android,
                              ),
                            ),
                          );
                      hostPopped = true;
                    },
                    child: const Text('Open scan'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('test_open_android_scan')));
        await tester.pumpAndSettle();

        // 1. Cancellation is a silent no-op.
        await tester.tap(find.byKey(const Key('id_scan_choose_image_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('ocr_failed_banner')), findsNothing);
        expect(backend.scanCount, 0);

        // 2. Plugin error shows safe message without surfacing raw error text.
        pickerMode = 'throw';
        await tester.tap(find.byKey(const Key('id_scan_choose_image_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('ocr_failed_banner')), findsOneWidget);
        expect(find.textContaining('synthetic_picker_error'), findsNothing);
        expect(backend.scanCount, 0);

        // 3. Invalid extension rejected client-side without upload and cached file deleted.
        pickerMode = 'invalid_ext';
        await tester.tap(find.byKey(const Key('ocr_retry_button')));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Use a JPEG, PNG, or WebP image'),
          findsOneWidget,
        );
        expect(backend.scanCount, 0);
        expect(activeCachedFile!.existsSync(), isFalse);
        expect(activeCachedFile!.parent.existsSync(), isFalse);

        // 4. Oversize (> 5 MiB) rejected before stream consumption/upload and cached file deleted.
        pickerMode = 'oversize';
        await tester.tap(find.byKey(const Key('ocr_retry_button')));
        await tester.pumpAndSettle();
        expect(find.textContaining('exceeds the 5 MiB limit'), findsOneWidget);
        expect(backend.scanCount, 0);
        expect(activeCachedFile!.existsSync(), isFalse);
        expect(activeCachedFile!.parent.existsSync(), isFalse);

        // 4b. Unreadable / empty cached file fails cleanly and removes cached file.
        pickerMode = 'read_error';
        await tester.tap(find.byKey(const Key('ocr_retry_button')));
        await _pumpThroughFileIo(
          tester,
          isDone: () => find
              .textContaining('Selected image could not be read.')
              .evaluate()
              .isNotEmpty,
        );
        expect(
          find.textContaining('Selected image could not be read.'),
          findsOneWidget,
        );
        expect(backend.scanCount, 0);
        expect(activeCachedFile!.existsSync(), isFalse);
        expect(activeCachedFile!.parent.existsSync(), isFalse);

        // 5. Server 413/415/422/503/504/500 -> fixed safe fallback messages;
        // raw backend detail is never surfaced and each cached copy is deleted.
        pickerMode = 'valid';
        for (final entry in <(int, String, String)>[
          (413, 'raw_413_backend_detail', 'exceeds the 5 MiB limit'),
          (415, 'raw_415_backend_detail', 'Use a JPEG, PNG, or WebP image'),
          (422, 'raw_422_backend_detail', 'The image could not be processed.'),
          (503, 'raw_503_backend_detail', 'currently unavailable'),
          (504, 'raw_504_backend_detail', 'timed out'),
          (500, 'raw_500_internal_detail', 'University ID scan failed.'),
        ]) {
          backend.scanStatus = entry.$1;
          backend.scanResponse = {'detail': entry.$2};
          final targetCount = backend.scanCount + 1;
          await tester.tap(find.byKey(const Key('ocr_retry_button')));
          await _pumpThroughFileIo(
            tester,
            isDone: () => backend.scanCount >= targetCount,
          );
          expect(find.textContaining(entry.$3), findsOneWidget);
          expect(find.textContaining(entry.$2), findsNothing);
          expect(activeCachedFile!.existsSync(), isFalse);
          expect(activeCachedFile!.parent.existsSync(), isFalse);
        }

        // 6. Empty OCR suggestions -> fixed safe failed state (never echoes server message).
        backend.scanStatus = 200;
        backend.scanResponse = {
          'suggested_full_name': null,
          'suggested_student_number': null,
          'full_name_confidence': null,
          'student_number_confidence': null,
          'manual_entry_required': true,
          'message': 'raw_empty_ocr_server_message',
        };
        final emptyCount = backend.scanCount + 1;
        await tester.tap(find.byKey(const Key('ocr_retry_button')));
        await _pumpThroughFileIo(
          tester,
          isDone: () => backend.scanCount >= emptyCount,
        );
        expect(
          find.textContaining('raw_empty_ocr_server_message'),
          findsNothing,
        );
        expect(
          find.textContaining(
            'No English name or student ID could be extracted.',
          ),
          findsOneWidget,
        );
        expect(activeCachedFile!.existsSync(), isFalse);
        expect(activeCachedFile!.parent.existsSync(), isFalse);

        // 7. Partial OCR suggestion -> fixed safe partial warning (never echoes server message),
        // cached file is deleted, and unrelated attachment cache file stays untouched.
        backend.scanResponse = {
          'suggested_full_name': 'Student Two',
          'suggested_student_number': null,
          'full_name_confidence': 0.85,
          'student_number_confidence': null,
          'manual_entry_required': true,
          'message': 'raw_partial_ocr_server_message',
        };
        final partialCount = backend.scanCount + 1;
        await tester.tap(find.byKey(const Key('ocr_retry_button')));
        await _pumpThroughFileIo(
          tester,
          isDone: () => backend.scanCount >= partialCount,
        );
        expect(activeCachedFile!.existsSync(), isFalse);
        expect(activeCachedFile!.parent.existsSync(), isFalse);
        expect(siblingCached.existsSync(), isTrue);
        expect(find.byKey(const Key('ocr_review_notice')), findsOneWidget);
        expect(
          find.textContaining('raw_partial_ocr_server_message'),
          findsNothing,
        );
        expect(find.textContaining('Partial suggestion'), findsOneWidget);

        // 8. Successful full Android OCR scan also deletes its cached copy.
        backend.scanResponse = {
          'suggested_full_name': 'Student One',
          'suggested_student_number': '000000001',
          'full_name_confidence': 0.92,
          'student_number_confidence': 0.90,
          'manual_entry_required': false,
          'message': 'Review suggestions.',
        };
        final successCount = backend.scanCount + 1;
        await tester.tap(find.byKey(const Key('ocr_retake_button')));
        await _pumpThroughFileIo(
          tester,
          isDone: () => backend.scanCount >= successCount,
        );
        expect(activeCachedFile!.existsSync(), isFalse);
        expect(activeCachedFile!.parent.existsSync(), isFalse);
        expect(siblingCached.existsSync(), isTrue);
        expect(find.text('Student One'), findsOneWidget);

        await tester.tap(find.byKey(const Key('ocr_manual_button')));
        await tester.pumpAndSettle();
        expect(hostPopped, isTrue);
        expect(returnedSelection, isNull);
      },
    );
  });
}
