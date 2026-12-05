import '../../core/network/api_client.dart';
import '../models/progress_models.dart';

class ProgressRepository {
  const ProgressRepository(this._client);

  final ApiClient _client;

  Future<TeamProgressSummary> getTeamProgress(String teamId) async {
    final json = await _client.getJson('/teams/$teamId/progress');
    return TeamProgressSummary.fromJson(json as Map<String, dynamic>);
  }

  Future<List<CalendarItem>> getTeamCalendar({
    required String teamId,
    required DateTime startAt,
    required DateTime endAt,
  }) async {
    final json = await _client.getJson(
      '/teams/$teamId/calendar',
      queryParameters: {
        'start_at': startAt.toUtc().toIso8601String(),
        'end_at': endAt.toUtc().toIso8601String(),
      },
    );
    final list = json as List<dynamic>;
    return list
        .map((e) => CalendarItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
