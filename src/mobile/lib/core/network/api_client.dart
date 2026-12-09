import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import 'api_error.dart';

typedef TokenProvider = String? Function();
typedef UnauthorizedCallback = Future<void> Function();

/// Lightweight HTTP client for the GradTrack FastAPI backend.
///
/// Injects bearer tokens automatically and never logs tokens, credentials,
/// or uploaded file contents.
class ApiClient {
  ApiClient({
    required String baseUrl,
    http.Client? httpClient,
    this._tokenProvider,
    this._onUnauthorized,
    this._timeout = const Duration(seconds: 20),
  }) : _baseUrl = AppConfig.normalizeBaseUrl(baseUrl),
       _http = httpClient ?? http.Client();

  String _baseUrl;
  final http.Client _http;
  final TokenProvider? _tokenProvider;
  final UnauthorizedCallback? _onUnauthorized;
  final Duration _timeout;

  String get baseUrl => _baseUrl;

  void updateBaseUrl(String newBaseUrl) {
    _baseUrl = AppConfig.normalizeBaseUrl(newBaseUrl);
  }

  Uri buildUri(String path, [Map<String, String>? queryParameters]) {
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$_baseUrl$normalizedPath');
    if (queryParameters == null || queryParameters.isEmpty) {
      return uri;
    }
    return uri.replace(queryParameters: queryParameters);
  }

  Map<String, String> _headers({bool jsonBody = false, String? token}) {
    final headers = <String, String>{'Accept': 'application/json'};
    if (jsonBody) {
      headers['Content-Type'] = 'application/json';
    }
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  Future<void> _notifyUnauthorizedFor(String? requestToken) async {
    if (_tokenProvider?.call() != requestToken) return;
    await _onUnauthorized?.call();
  }

  Future<dynamic> getJson(
    String path, {
    Map<String, String>? queryParameters,
    bool allowUnauthorizedCallback = true,
    Duration? timeout,
  }) async {
    return _sendJson(
      method: 'GET',
      path: path,
      queryParameters: queryParameters,
      allowUnauthorizedCallback: allowUnauthorizedCallback,
      timeout: timeout,
    );
  }

  /// Requests a candidate server without using the active URL or bearer token.
  Future<dynamic> getJsonAtBaseUrl(
    String baseUrl,
    String path, {
    Duration timeout = const Duration(seconds: 90),
  }) async {
    final validation = AppConfig.validateBaseUrl(baseUrl);
    if (validation != null) {
      throw ApiException(message: validation, statusCode: 400);
    }
    final normalizedBaseUrl = AppConfig.normalizeBaseUrl(baseUrl);
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$normalizedBaseUrl$normalizedPath');

    try {
      final response = await _http
          .get(uri, headers: _headers())
          .timeout(timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException.fromResponse(response.statusCode, response.body);
      }
      if (response.body.trim().isEmpty) return null;
      return jsonDecode(response.body);
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException(
        message: 'The server is taking longer to respond. It may be starting up; try again shortly.',
        isNetworkError: true,
      );
    } catch (_) {
      throw const ApiException(
        message: 'Could not reach the selected GradTrack server. Check the URL and network, then try again.',
        isNetworkError: true,
      );
    }
  }

  Future<dynamic> postJson(
    String path, {
    Object? body,
    bool allowUnauthorizedCallback = true,
    Duration? timeout,
  }) async {
    return _sendJson(
      method: 'POST',
      path: path,
      body: body,
      allowUnauthorizedCallback: allowUnauthorizedCallback,
      timeout: timeout,
    );
  }

  Future<dynamic> putJson(
    String path, {
    Object? body,
    bool allowUnauthorizedCallback = true,
  }) async {
    return _sendJson(
      method: 'PUT',
      path: path,
      body: body,
      allowUnauthorizedCallback: allowUnauthorizedCallback,
    );
  }

  Future<dynamic> patchJson(
    String path, {
    Object? body,
    bool allowUnauthorizedCallback = true,
  }) async {
    return _sendJson(
      method: 'PATCH',
      path: path,
      body: body,
      allowUnauthorizedCallback: allowUnauthorizedCallback,
    );
  }

  Future<void> delete(
    String path, {
    bool allowUnauthorizedCallback = true,
  }) async {
    await _sendJson(
      method: 'DELETE',
      path: path,
      allowUnauthorizedCallback: allowUnauthorizedCallback,
    );
  }

  Future<Uint8List?> getBytes(
    String path, {
    bool allowUnauthorizedCallback = true,
  }) async {
    final uri = buildUri(path);
    final requestToken = _tokenProvider?.call();
    try {
      final response = await _http
          .get(uri, headers: _headers(token: requestToken))
          .timeout(_timeout);
      _logOutcome('GET', path, response.statusCode);
      if (response.statusCode == 404) {
        return null;
      }
      if (response.statusCode == 401 && allowUnauthorizedCallback) {
        await _notifyUnauthorizedFor(requestToken);
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException.fromResponse(response.statusCode, response.body);
      }
      return response.bodyBytes;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException(
        message: 'The server took too long to respond. It may be starting up or temporarily unavailable; try again.',
        isNetworkError: true,
      );
    } catch (_) {
      throw const ApiException(
        message:
            'Could not reach the GradTrack API. Verify server URL and network.',
        isNetworkError: true,
      );
    }
  }

  Future<dynamic> postMultipartFile(
    String path, {
    required String fieldName,
    required String filename,
    required List<int> bytes,
    String? contentType,
    bool allowUnauthorizedCallback = true,
  }) async {
    final uri = buildUri(path);
    final requestToken = _tokenProvider?.call();
    try {
      final request = http.MultipartRequest('POST', uri);
      if (requestToken != null && requestToken.isNotEmpty) {
        request.headers['Authorization'] = 'Bearer $requestToken';
      }
      request.headers['Accept'] = 'application/json';
      request.files.add(
        http.MultipartFile.fromBytes(
          fieldName,
          bytes,
          filename: filename,
          contentType: contentType != null
              ? http.MediaType.parse(contentType)
              : null,
        ),
      );
      final streamed = await _http
          .send(request)
          .timeout(const Duration(seconds: 60));
      final response = await http.Response.fromStream(streamed);
      _logOutcome('POST', path, response.statusCode);
      if (response.statusCode == 401 && allowUnauthorizedCallback) {
        await _notifyUnauthorizedFor(requestToken);
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException.fromResponse(response.statusCode, response.body);
      }
      if (response.body.trim().isEmpty) {
        return null;
      }
      return jsonDecode(response.body);
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException(
        message: 'File upload timed out. Try again on a stable connection.',
        isNetworkError: true,
      );
    } catch (_) {
      throw const ApiException(
        message: 'Could not upload file to the GradTrack API.',
        isNetworkError: true,
      );
    }
  }

  Future<dynamic> _sendJson({
    required String method,
    required String path,
    Map<String, String>? queryParameters,
    Object? body,
    required bool allowUnauthorizedCallback,
    Duration? timeout,
  }) async {
    final uri = buildUri(path, queryParameters);
    final hasBody = body != null;
    final encodedBody = hasBody ? jsonEncode(body) : null;
    final requestToken = _tokenProvider?.call();
    final headers = _headers(jsonBody: hasBody, token: requestToken);

    try {
      late final http.Response response;
      final requestTimeout = timeout ?? _timeout;
      switch (method) {
        case 'GET':
          response = await _http
              .get(uri, headers: headers)
              .timeout(requestTimeout);
        case 'POST':
          response = await _http
              .post(uri, headers: headers, body: encodedBody)
              .timeout(requestTimeout);
        case 'PUT':
          response = await _http
              .put(uri, headers: headers, body: encodedBody)
              .timeout(requestTimeout);
        case 'PATCH':
          response = await _http
              .patch(uri, headers: headers, body: encodedBody)
              .timeout(requestTimeout);
        case 'DELETE':
          response = await _http
              .delete(uri, headers: headers)
              .timeout(requestTimeout);
        default:
          throw UnsupportedError('Unsupported HTTP method $method');
      }

      _logOutcome(method, path, response.statusCode);

      if (response.statusCode == 401 && allowUnauthorizedCallback) {
        await _notifyUnauthorizedFor(requestToken);
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException.fromResponse(response.statusCode, response.body);
      }
      if (response.statusCode == 204 || response.body.trim().isEmpty) {
        return null;
      }
      return jsonDecode(response.body);
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException(
        message:
            'Request timed out. Check your connection to the GradTrack API.',
        isNetworkError: true,
      );
    } catch (_) {
      throw const ApiException(
        message:
            'Could not reach the GradTrack API. Verify server URL and network.',
        isNetworkError: true,
      );
    }
  }

  void _logOutcome(String method, String path, int statusCode) {
    if (kDebugMode) {
      debugPrint('GradTrack API $method $path -> $statusCode');
    }
  }
}
