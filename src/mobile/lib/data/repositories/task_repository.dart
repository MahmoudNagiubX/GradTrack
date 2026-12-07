import 'dart:typed_data';

import '../../core/network/api_client.dart';
import '../models/task_models.dart';

class TaskRepository {
  const TaskRepository(this._client);

  final ApiClient _client;

  Future<List<TaskItem>> listTasks(
    String teamId, {
    TaskStatus? status,
    String? assigneeId,
    TaskPriority? priority,
    String? milestoneId,
  }) async {
    final query = <String, String>{};
    if (status != null) query['status'] = status.apiValue;
    if (assigneeId != null) query['assignee_id'] = assigneeId;
    if (priority != null) query['priority'] = priority.apiValue;
    if (milestoneId != null) query['milestone_id'] = milestoneId;

    final json = await _client.getJson(
      '/teams/$teamId/tasks',
      queryParameters: query,
    );
    final list = json as List<dynamic>;
    return list
        .map((e) => TaskItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<TaskDetail> getTaskDetail({
    required String teamId,
    required String taskId,
  }) async {
    final json = await _client.getJson('/teams/$teamId/tasks/$taskId');
    return TaskDetail.fromJson(json as Map<String, dynamic>);
  }

  Future<TaskItem> createTask({
    required String teamId,
    required String title,
    required String assigneeId,
    String? description,
    TaskPriority priority = TaskPriority.medium,
    DateTime? dueAt,
    int? estimatedMinutes,
    String? milestoneId,
    String? parentTaskId,
  }) async {
    final payload = <String, dynamic>{
      'title': title.trim(),
      'assignee_id': assigneeId,
      'priority': priority.apiValue,
    };
    if (description != null && description.trim().isNotEmpty) {
      payload['description'] = description.trim();
    }
    if (dueAt != null) {
      payload['due_at'] = dueAt.toUtc().toIso8601String();
    }
    if (estimatedMinutes != null) {
      payload['estimated_minutes'] = estimatedMinutes;
    }
    if (milestoneId != null) {
      payload['milestone_id'] = milestoneId;
    }
    if (parentTaskId != null) {
      payload['parent_task_id'] = parentTaskId;
    }

    final json = await _client.postJson('/teams/$teamId/tasks', body: payload);
    return TaskItem.fromJson(json as Map<String, dynamic>);
  }

  Future<TaskItem> updateTask({
    required String teamId,
    required String taskId,
    String? title,
    String? description,
    bool clearDescription = false,
    String? assigneeId,
    TaskPriority? priority,
    DateTime? dueAt,
    bool clearDueAt = false,
    int? estimatedMinutes,
    bool clearEstimatedMinutes = false,
    String? milestoneId,
    bool clearMilestoneId = false,
  }) async {
    final payload = <String, dynamic>{};
    if (title != null) payload['title'] = title.trim();
    if (clearDescription) {
      payload['description'] = null;
    } else if (description != null) {
      final trimmed = description.trim();
      payload['description'] = trimmed.isEmpty ? null : trimmed;
    }
    if (assigneeId != null) payload['assignee_id'] = assigneeId;
    if (priority != null) payload['priority'] = priority.apiValue;
    if (clearDueAt) {
      payload['due_at'] = null;
    } else if (dueAt != null) {
      payload['due_at'] = dueAt.toUtc().toIso8601String();
    }
    if (clearEstimatedMinutes) {
      payload['estimated_minutes'] = null;
    } else if (estimatedMinutes != null) {
      payload['estimated_minutes'] = estimatedMinutes;
    }
    if (clearMilestoneId) {
      payload['milestone_id'] = null;
    } else if (milestoneId != null) {
      payload['milestone_id'] = milestoneId;
    }

    final json = await _client.patchJson(
      '/teams/$teamId/tasks/$taskId',
      body: payload,
    );
    return TaskItem.fromJson(json as Map<String, dynamic>);
  }

  Future<TaskItem> updateTaskStatus({
    required String teamId,
    required String taskId,
    required TaskStatus status,
  }) async {
    final json = await _client.patchJson(
      '/teams/$teamId/tasks/$taskId/status',
      body: {'status': status.apiValue},
    );
    return TaskItem.fromJson(json as Map<String, dynamic>);
  }

  Future<List<TaskActivity>> listActivity({
    required String teamId,
    required String taskId,
  }) async {
    final json = await _client.getJson('/teams/$teamId/tasks/$taskId/activity');
    final list = json as List<dynamic>;
    return list
        .map((e) => TaskActivity.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<TaskChecklistItem> addChecklistItem({
    required String teamId,
    required String taskId,
    required String itemText,
  }) async {
    final json = await _client.postJson(
      '/teams/$teamId/tasks/$taskId/checklist',
      body: {'item_text': itemText.trim()},
    );
    return TaskChecklistItem.fromJson(json as Map<String, dynamic>);
  }

  Future<TaskChecklistItem> updateChecklistItem({
    required String teamId,
    required String taskId,
    required String itemId,
    bool? isDone,
    String? itemText,
  }) async {
    final body = <String, dynamic>{};
    if (isDone != null) body['is_done'] = isDone;
    if (itemText != null) body['item_text'] = itemText.trim();
    final json = await _client.patchJson(
      '/teams/$teamId/tasks/$taskId/checklist/$itemId',
      body: body,
    );
    return TaskChecklistItem.fromJson(json as Map<String, dynamic>);
  }

  Future<List<TaskComment>> listComments({
    required String teamId,
    required String taskId,
  }) async {
    final json = await _client.getJson('/teams/$teamId/tasks/$taskId/comments');
    final list = json as List<dynamic>;
    return list
        .map((e) => TaskComment.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<TaskComment> addComment({
    required String teamId,
    required String taskId,
    required String content,
  }) async {
    final json = await _client.postJson(
      '/teams/$teamId/tasks/$taskId/comments',
      body: {'content': content.trim()},
    );
    return TaskComment.fromJson(json as Map<String, dynamic>);
  }

  Future<List<TaskAttachment>> listAttachments({
    required String teamId,
    required String taskId,
  }) async {
    final json = await _client.getJson(
      '/teams/$teamId/tasks/$taskId/attachments',
    );
    final list = json as List<dynamic>;
    return list
        .map((e) => TaskAttachment.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<TaskAttachment> uploadAttachment({
    required String teamId,
    required String taskId,
    required String filename,
    required List<int> bytes,
    String? contentType,
  }) async {
    final json = await _client.postMultipartFile(
      '/teams/$teamId/tasks/$taskId/attachments',
      fieldName: 'file',
      filename: filename,
      bytes: bytes,
      contentType: contentType,
    );
    return TaskAttachment.fromJson(json as Map<String, dynamic>);
  }

  Future<Uint8List?> downloadAttachment({
    required String teamId,
    required String taskId,
    required String attachmentId,
  }) {
    return _client.getBytes(
      '/teams/$teamId/tasks/$taskId/attachments/$attachmentId/download',
    );
  }
}
