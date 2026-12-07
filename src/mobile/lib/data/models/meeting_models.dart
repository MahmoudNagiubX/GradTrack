/// Team-scoped meeting records returned by the GradTrack API.
class ProjectMeeting {
  const ProjectMeeting({
    required this.id,
    required this.teamId,
    required this.title,
    required this.meetingAt,
    required this.notes,
    required this.createdBy,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String teamId;
  final String title;
  final DateTime meetingAt;
  final String notes;
  final String createdBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory ProjectMeeting.fromJson(Map<String, dynamic> json) {
    return ProjectMeeting(
      id: json['id'] as String,
      teamId: json['team_id'] as String,
      title: json['title'] as String,
      meetingAt: DateTime.parse(json['meeting_at'] as String).toUtc(),
      notes: (json['notes'] as String?) ?? '',
      createdBy: json['created_by'] as String,
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
      updatedAt: DateTime.parse(json['updated_at'] as String).toUtc(),
    );
  }
}

class MeetingDecision {
  const MeetingDecision({
    required this.id,
    required this.meetingId,
    required this.description,
    required this.createdBy,
    required this.createdAt,
  });

  final String id;
  final String meetingId;
  final String description;
  final String createdBy;
  final DateTime createdAt;

  factory MeetingDecision.fromJson(Map<String, dynamic> json) {
    return MeetingDecision(
      id: json['id'] as String,
      meetingId: json['meeting_id'] as String,
      description: json['description'] as String,
      createdBy: json['created_by'] as String,
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
    );
  }
}

class MeetingActionItem {
  const MeetingActionItem({
    required this.id,
    required this.meetingId,
    required this.description,
    required this.assigneeId,
    required this.dueAt,
    required this.taskId,
    required this.createdBy,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String meetingId;
  final String description;
  final String assigneeId;
  final DateTime dueAt;
  final String? taskId;
  final String createdBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory MeetingActionItem.fromJson(Map<String, dynamic> json) {
    return MeetingActionItem(
      id: json['id'] as String,
      meetingId: json['meeting_id'] as String,
      description: json['description'] as String,
      assigneeId: json['assignee_id'] as String,
      dueAt: DateTime.parse(json['due_at'] as String).toUtc(),
      taskId: json['task_id'] as String?,
      createdBy: json['created_by'] as String,
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
      updatedAt: DateTime.parse(json['updated_at'] as String).toUtc(),
    );
  }
}
