import '../../core/network/api_client.dart';
import '../models/meeting_models.dart';

class MeetingRepository {
  const MeetingRepository(this._client);

  final ApiClient _client;

  String _teamPath(String teamId) => '/teams/$teamId/meetings';

  Future<List<ProjectMeeting>> listMeetings(
    String teamId, {
    int limit = 50,
    int offset = 0,
  }) async {
    final result = await _client.getJson(
      _teamPath(teamId),
      queryParameters: {'limit': '$limit', 'offset': '$offset'},
    );
    return (result as List<dynamic>)
        .map((value) => ProjectMeeting.fromJson(value as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<ProjectMeeting> getMeeting({
    required String teamId,
    required String meetingId,
  }) async {
    final result = await _client.getJson('${_teamPath(teamId)}/$meetingId');
    return ProjectMeeting.fromJson(result as Map<String, dynamic>);
  }

  Future<ProjectMeeting> createMeeting({
    required String teamId,
    required String title,
    required DateTime meetingAt,
    required String notes,
  }) async {
    final result = await _client.postJson(
      _teamPath(teamId),
      body: {
        'title': title.trim(),
        'meeting_at': meetingAt.toUtc().toIso8601String(),
        'notes': notes,
      },
    );
    return ProjectMeeting.fromJson(result as Map<String, dynamic>);
  }

  Future<ProjectMeeting> updateMeeting({
    required String teamId,
    required String meetingId,
    required Map<String, Object?> changes,
  }) async {
    final result = await _client.patchJson(
      '${_teamPath(teamId)}/$meetingId',
      body: changes,
    );
    return ProjectMeeting.fromJson(result as Map<String, dynamic>);
  }

  Future<void> deleteMeeting({
    required String teamId,
    required String meetingId,
  }) {
    return _client.delete('${_teamPath(teamId)}/$meetingId');
  }

  Future<List<MeetingDecision>> listDecisions({
    required String teamId,
    required String meetingId,
  }) async {
    final result = await _client.getJson(
      '${_teamPath(teamId)}/$meetingId/decisions',
    );
    return (result as List<dynamic>)
        .map((value) => MeetingDecision.fromJson(value as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<MeetingDecision> createDecision({
    required String teamId,
    required String meetingId,
    required String description,
  }) async {
    final result = await _client.postJson(
      '${_teamPath(teamId)}/$meetingId/decisions',
      body: {'description': description.trim()},
    );
    return MeetingDecision.fromJson(result as Map<String, dynamic>);
  }

  Future<List<MeetingActionItem>> listActionItems({
    required String teamId,
    required String meetingId,
  }) async {
    final result = await _client.getJson(
      '${_teamPath(teamId)}/$meetingId/action-items',
    );
    return (result as List<dynamic>)
        .map(
          (value) => MeetingActionItem.fromJson(value as Map<String, dynamic>),
        )
        .toList(growable: false);
  }

  Future<MeetingActionItem> createActionItem({
    required String teamId,
    required String meetingId,
    required String description,
    required String assigneeId,
    required DateTime dueAt,
    String? taskId,
  }) async {
    final result = await _client.postJson(
      '${_teamPath(teamId)}/$meetingId/action-items',
      body: {
        'description': description.trim(),
        'assignee_id': assigneeId,
        'due_at': dueAt.toUtc().toIso8601String(),
        'task_id': taskId,
      },
    );
    return MeetingActionItem.fromJson(result as Map<String, dynamic>);
  }

  Future<MeetingActionItem> updateActionItem({
    required String teamId,
    required String meetingId,
    required String actionItemId,
    required Map<String, Object?> changes,
  }) async {
    final result = await _client.patchJson(
      '${_teamPath(teamId)}/$meetingId/action-items/$actionItemId',
      body: changes,
    );
    return MeetingActionItem.fromJson(result as Map<String, dynamic>);
  }

  Future<void> deleteActionItem({
    required String teamId,
    required String meetingId,
    required String actionItemId,
  }) {
    return _client.delete(
      '${_teamPath(teamId)}/$meetingId/action-items/$actionItemId',
    );
  }
}
