import 'dart:convert';

/// Typed API / network exception mapped from FastAPI responses.
class ApiException implements Exception {
  const ApiException({
    required this.message,
    this.statusCode,
    this.fieldErrors = const <String, String>{},
    this.isNetworkError = false,
  });

  final String message;
  final int? statusCode;
  final Map<String, String> fieldErrors;
  final bool isNetworkError;

  bool get isUnauthorized => statusCode == 401;
  bool get isForbidden => statusCode == 403;
  bool get isNotFound => statusCode == 404;
  bool get isConflict => statusCode == 409;
  bool get isValidationError => statusCode == 422;
  bool get isServiceUnavailable => statusCode == 503;

  @override
  String toString() =>
      'ApiException(statusCode: $statusCode, isNetworkError: $isNetworkError, message: $message)';

  /// Parses FastAPI `{"detail": ...}` (string or 422 validation item list).
  static ApiException fromResponse(int statusCode, String body) {
    final fieldErrors = <String, String>{};
    String? parsedMessage;

    if (body.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(body);
        if (decoded is Map<String, dynamic>) {
          final detail = decoded['detail'];
          if (detail is String && detail.trim().isNotEmpty) {
            parsedMessage = detail.trim();
          } else if (detail is List) {
            final messages = <String>[];
            for (final item in detail) {
              if (item is Map<String, dynamic>) {
                final msg = item['msg']?.toString().trim();
                final loc = item['loc'];
                String? field;
                if (loc is List && loc.isNotEmpty) {
                  final last = loc.last?.toString();
                  if (last != null && last != 'body') {
                    field = last;
                  }
                }
                if (msg != null && msg.isNotEmpty) {
                  final cleanMsg = msg.replaceFirst(
                    RegExp(r'^Value error,\s*'),
                    '',
                  );
                  if (field != null && !fieldErrors.containsKey(field)) {
                    fieldErrors[field] = cleanMsg;
                  }
                  messages.add(cleanMsg);
                }
              }
            }
            if (messages.isNotEmpty) {
              parsedMessage = messages.join('\n');
            }
          }
        }
      } catch (_) {
        // Ignore non-JSON body; fall back to status-based message.
      }
    }

    return ApiException(
      statusCode: statusCode,
      fieldErrors: fieldErrors,
      message: parsedMessage ?? _defaultMessageForStatus(statusCode),
    );
  }

  static String _defaultMessageForStatus(int statusCode) {
    switch (statusCode) {
      case 401:
        return 'Your session has expired or credentials are invalid. Please sign in again.';
      case 403:
        return 'You do not have permission to perform this action.';
      case 404:
        return 'The requested item was not found.';
      case 409:
        return 'This action conflicts with the current state. Refresh and try again.';
      case 413:
        return 'The selected file exceeds the maximum allowed size.';
      case 422:
        return 'Please check the highlighted fields and try again.';
      case 503:
        return 'The backend service is temporarily unavailable.';
      default:
        if (statusCode >= 500) {
          return 'A server error occurred (HTTP $statusCode).';
        }
        return 'Request failed (HTTP $statusCode).';
    }
  }
}
