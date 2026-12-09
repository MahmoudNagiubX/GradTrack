import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gradtrack_mobile/app.dart';
import 'package:gradtrack_mobile/core/config/app_config.dart';
import 'package:gradtrack_mobile/core/network/api_client.dart';
import 'package:gradtrack_mobile/core/network/api_error.dart';
import 'package:gradtrack_mobile/core/storage/preferences_storage.dart';
import 'package:gradtrack_mobile/core/storage/token_storage.dart';
import 'package:gradtrack_mobile/state/session_controller.dart';
import 'package:gradtrack_mobile/state/workspace_controller.dart';
import 'package:gradtrack_mobile/ui/screens/auth_screen.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _productionApi = 'https://gradtrack-api-vy96.onrender.com';

class _TokenMemory implements TokenStorage {
  String? token;
  String? apiBaseUrl;

  @override
  Future<void> clearToken() async {
    token = null;
    apiBaseUrl = null;
  }

  @override
  Future<String?> readToken() async => token;

  @override
  Future<String?> readTokenApiBaseUrl() async => apiBaseUrl;

  @override
  Future<void> writeToken(String value) async {
    token = value;
  }

  @override
  Future<void> writeTokenApiBaseUrl(String? value) async {
    apiBaseUrl = value;
  }
}

class _Harness {
  _Harness({
    String baseUrl = 'https://api-a.example.test',
    bool allowRuntimeApiUrlOverride = true,
    _TokenMemory? tokenStorage,
    this.pendingCandidateHealth,
    this.unreachableCandidateHealth = false,
  }) : tokenStorage = tokenStorage ?? _TokenMemory() {
    final preferences = MemoryPreferencesStorage();
    late SessionController session;
    apiClient = ApiClient(
      baseUrl: baseUrl,
      httpClient: MockClient(_handle),
      tokenProvider: () => this.tokenStorage.token,
    );
    session = SessionController(
      initialConfig: AppConfig(
        apiBaseUrl: baseUrl,
        allowRuntimeApiUrlOverride: allowRuntimeApiUrlOverride,
      ),
      tokenStorage: this.tokenStorage,
      preferencesStorage: preferences,
      apiClient: apiClient,
    );
    this.session = session;
    this.preferences = preferences;
  }

  final _TokenMemory tokenStorage;
  final Completer<http.Response>? pendingCandidateHealth;
  final bool unreachableCandidateHealth;
  final List<http.Request> requests = <http.Request>[];
  late final ApiClient apiClient;
  late final SessionController session;
  late final MemoryPreferencesStorage preferences;

  Future<http.Response> _handle(http.Request request) async {
    requests.add(request);
    final path = request.url.path;
    if (path == '/health') {
      if (request.url.host == 'candidate.example.test' &&
          pendingCandidateHealth != null) {
        return pendingCandidateHealth!.future;
      }
      if (request.url.host == 'unreachable.example.test' ||
          (unreachableCandidateHealth &&
              request.url.host == 'candidate.example.test')) {
        throw const SocketException('Synthetic unreachable host');
      }
      return http.Response('{"status":"ok"}', 200);
    }
    if (path == '/auth/login') {
      return http.Response(
        '{"access_token":"gt64-synthetic-token","token_type":"Bearer","expires_in":900}',
        200,
      );
    }
    if (path == '/auth/me') {
      if (_authorization(request) != 'Bearer gt64-synthetic-token') {
        return http.Response('{"detail":"Unauthorized"}', 401);
      }
      return http.Response(
        '{"id":"gt64-user","email":"synthetic@example.test","display_name":"Synthetic Student","system_role":"student","has_avatar":false}',
        200,
      );
    }
    if (path == '/teams') {
      return http.Response('[]', 200);
    }
    if (path == '/auth/me/avatar') {
      return http.Response('{"detail":"Avatar not found"}', 404);
    }
    return http.Response('{"detail":"Not found"}', 404);
  }

  static String? _authorization(http.Request request) {
    for (final entry in request.headers.entries) {
      if (entry.key.toLowerCase() == 'authorization') return entry.value;
    }
    return null;
  }

  void dispose() => session.dispose();
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  test('production configuration defaults to the approved HTTPS API', () {
    expect(AppConfig.productionApiBaseUrl, _productionApi);
    expect(AppConfig.envApiBaseUrl, _productionApi);
    expect(AppConfig.fromEnvironment().apiBaseUrl, _productionApi);
  });

  test(
    'candidate health request is unauthenticated and leaves active URL intact',
    () async {
      final sent = <http.Request>[];
      final client = ApiClient(
        baseUrl: 'https://api-a.example.test',
        tokenProvider: () => 'old-server-secret',
        httpClient: MockClient((request) async {
          sent.add(request);
          return http.Response('{"status":"ok"}', 200);
        }),
      );

      final response = await client.getJsonAtBaseUrl(
        'https://candidate.example.test',
        '/health',
        timeout: const Duration(seconds: 1),
      );

      expect(response, {'status': 'ok'});
      expect(sent.single.url.host, 'candidate.example.test');
      expect(_Harness._authorization(sent.single), isNull);
      expect(client.baseUrl, 'https://api-a.example.test');
    },
  );

  test(
    'candidate health timeout gives a retryable cold-start message',
    () async {
      final client = ApiClient(
        baseUrl: 'https://api-a.example.test',
        httpClient: MockClient((request) async {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return http.Response('{"status":"ok"}', 200);
        }),
      );

      await expectLater(
        client.getJsonAtBaseUrl(
          'https://candidate.example.test',
          '/health',
          timeout: const Duration(milliseconds: 1),
        ),
        throwsA(
          isA<ApiException>().having(
            (error) => error.message,
            'message',
            contains('starting up'),
          ),
        ),
      );
    },
  );

  test(
    'changing server clears session and token before new-server requests',
    () async {
      final harness = _Harness();
      addTearDown(harness.dispose);

      await harness.session.signIn(
        email: 'synthetic@example.test',
        password: 'G7v2aQx!',
      );
      expect(harness.session.isAuthenticated, isTrue);
      expect(harness.tokenStorage.token, isNotNull);
      expect(harness.tokenStorage.apiBaseUrl, 'https://api-a.example.test');

      await harness.session.updateApiBaseUrl('https://candidate.example.test');

      expect(harness.session.apiBaseUrl, 'https://candidate.example.test');
      expect(harness.session.isAuthenticated, isFalse);
      expect(harness.session.currentUser, isNull);
      expect(harness.session.teams, isEmpty);
      expect(harness.session.phase, SessionPhase.unauthenticated);
      expect(harness.tokenStorage.token, isNull);
      expect(harness.tokenStorage.apiBaseUrl, isNull);

      try {
        await harness.apiClient.getJson(
          '/auth/me',
          allowUnauthorizedCallback: false,
        );
      } catch (_) {}
      final requestToNewHost = harness.requests
          .where((request) => request.url.host == 'candidate.example.test')
          .last;
      expect(_Harness._authorization(requestToNewHost), isNull);
    },
  );

  test(
    'invalid or unreachable server leaves active session and URL unchanged',
    () async {
      final harness = _Harness(unreachableCandidateHealth: true);
      addTearDown(harness.dispose);
      await harness.session.signIn(
        email: 'synthetic@example.test',
        password: 'G7v2aQx!',
      );
      final token = harness.tokenStorage.token;

      await expectLater(
        harness.session.updateApiBaseUrl('ftp://invalid.example.test'),
        throwsA(isA<ApiException>()),
      );
      await expectLater(
        harness.session.updateApiBaseUrl('https://unreachable.example.test'),
        throwsA(isA<ApiException>()),
      );

      expect(harness.session.apiBaseUrl, 'https://api-a.example.test');
      expect(harness.session.isAuthenticated, isTrue);
      expect(harness.tokenStorage.token, token);
      expect(harness.tokenStorage.apiBaseUrl, 'https://api-a.example.test');
      expect(await harness.preferences.readApiBaseUrlOverride(), isNull);
      final candidateRequest = harness.requests.lastWhere(
        (request) => request.url.host == 'unreachable.example.test',
      );
      expect(_Harness._authorization(candidateRequest), isNull);
    },
  );

  test('bootstrap discards a token bound to a different backend', () async {
    final storage = _TokenMemory();
    final first = _Harness(tokenStorage: storage);
    await first.session.signIn(
      email: 'synthetic@example.test',
      password: 'G7v2aQx!',
    );
    first.dispose();
    expect(storage.apiBaseUrl, 'https://api-a.example.test');

    final restarted = _Harness(
      baseUrl: 'https://candidate.example.test',
      tokenStorage: storage,
    );
    addTearDown(restarted.dispose);
    await restarted.preferences.writeApiBaseUrlOverride(
      'https://candidate.example.test',
    );

    await restarted.session.bootstrap();

    expect(storage.token, isNull);
    expect(storage.apiBaseUrl, isNull);
    expect(restarted.session.currentUser, isNull);
    expect(
      restarted.requests.where((request) => request.url.path == '/auth/me'),
      isEmpty,
    );
  });

  testWidgets(
    'auth server settings do not mutate the active URL and can close during health check',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final health = Completer<http.Response>();
      final harness = _Harness(pendingCandidateHealth: health);
      addTearDown(harness.dispose);
      harness.session.openAuth();
      final workspace = WorkspaceController(harness.session);
      addTearDown(workspace.dispose);

      await tester.pumpWidget(
        GradTrackApp(
          sessionController: harness.session,
          workspaceController: workspace,
          autoBootstrap: false,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('API server settings'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('server_url_field')),
        'https://candidate.example.test',
      );
      await tester.tap(find.byKey(const Key('server_url_test_button')));
      await tester.pump();
      await tester.pump();

      expect(harness.session.apiBaseUrl, 'https://api-a.example.test');
      expect(
        ModalRoute.of(tester.element(find.text('API Server Connection'))),
        isNotNull,
      );

      Navigator.of(tester.element(find.text('API Server Connection'))).pop();
      await tester.pumpAndSettle();
      health.complete(http.Response('{"status":"ok"}', 200));
      await tester.pump();
      await tester.pumpAndSettle();

      expect(harness.session.apiBaseUrl, 'https://api-a.example.test');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'saving a valid URL with the keyboard open applies it after sheet closes',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final harness = _Harness();
      addTearDown(harness.dispose);
      harness.session.openAuth();
      final workspace = WorkspaceController(harness.session);
      addTearDown(workspace.dispose);

      await tester.pumpWidget(
        GradTrackApp(
          sessionController: harness.session,
          workspaceController: workspace,
          autoBootstrap: false,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('API server settings'));
      await tester.pumpAndSettle();
      final field = find.byKey(const Key('server_url_field'));
      await tester.enterText(field, 'https://candidate.example.test');
      await tester.showKeyboard(field);
      await tester.pump();
      await tester.ensureVisible(
        find.byKey(const Key('server_url_save_button')),
      );
      await tester.tap(find.byKey(const Key('server_url_save_button')));
      await tester.pumpAndSettle();

      expect(harness.session.apiBaseUrl, 'https://candidate.example.test');
      expect(harness.session.isAuthenticated, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('release configuration hides runtime server settings', (
    tester,
  ) async {
    final harness = _Harness(allowRuntimeApiUrlOverride: false);
    addTearDown(harness.dispose);
    harness.session.openAuth();

    await tester.pumpWidget(
      MaterialApp(home: AuthScreen(session: harness.session)),
    );

    expect(find.byTooltip('API server settings'), findsNothing);
  });

  testWidgets('unreachable URL cannot be saved from the auth sheet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final harness = _Harness(unreachableCandidateHealth: true);
    addTearDown(harness.dispose);
    harness.session.openAuth();
    final workspace = WorkspaceController(harness.session);
    addTearDown(workspace.dispose);

    await tester.pumpWidget(
      GradTrackApp(
        sessionController: harness.session,
        workspaceController: workspace,
        autoBootstrap: false,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('API server settings'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('server_url_field')),
      'https://unreachable.example.test',
    );
    await tester.tap(find.byKey(const Key('server_url_save_button')));
    await tester.pumpAndSettle();

    expect(find.text('API Server Connection'), findsOneWidget);
    expect(find.textContaining('Could not reach'), findsOneWidget);
    expect(harness.session.apiBaseUrl, 'https://api-a.example.test');
    expect(harness.session.isAuthenticated, isFalse);
    expect(tester.takeException(), isNull);
  });
}
