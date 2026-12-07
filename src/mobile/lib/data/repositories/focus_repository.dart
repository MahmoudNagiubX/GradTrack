import '../../core/network/api_client.dart';
import '../models/focus_models.dart';

class FocusRepository {
  const FocusRepository(this._client);

  final ApiClient _client;

  Future<FocusSession> startSession({String? taskId}) async {
    final json = await _client.postJson(
      '/focus-sessions',
      body: taskId != null ? {'task_id': taskId} : const <String, dynamic>{},
    );
    return FocusSession.fromJson(json as Map<String, dynamic>);
  }

  Future<List<FocusSession>> listSessions({
    int limit = 50,
    int offset = 0,
  }) async {
    final json = await _client.getJson(
      '/focus-sessions',
      queryParameters: {'limit': '$limit', 'offset': '$offset'},
    );
    final list = json as List<dynamic>;
    return list
        .map((e) => FocusSession.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<FocusSession> getSession(String sessionId) async {
    final json = await _client.getJson('/focus-sessions/$sessionId');
    return FocusSession.fromJson(json as Map<String, dynamic>);
  }

  Future<FocusSession> pauseSession(String sessionId) async {
    final json = await _client.postJson('/focus-sessions/$sessionId/pause');
    return FocusSession.fromJson(json as Map<String, dynamic>);
  }

  Future<FocusSession> resumeSession(String sessionId) async {
    final json = await _client.postJson('/focus-sessions/$sessionId/resume');
    return FocusSession.fromJson(json as Map<String, dynamic>);
  }

  Future<FocusSession> finishSession(String sessionId) async {
    final json = await _client.postJson('/focus-sessions/$sessionId/finish');
    return FocusSession.fromJson(json as Map<String, dynamic>);
  }
}
