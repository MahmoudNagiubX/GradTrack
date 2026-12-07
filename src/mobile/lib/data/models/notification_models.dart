class ReminderItem {
  const ReminderItem({
    required this.id,
    required this.kind,
    required this.sourceId,
    required this.teamId,
    required this.title,
    required this.dueAt,
    required this.isRead,
    this.readAt,
  });

  final String id;
  final String kind;
  final String sourceId;
  final String teamId;
  final String title;
  final DateTime dueAt;
  final bool isRead;
  final DateTime? readAt;

  bool get isOverdue => kind == 'task_overdue' || kind == 'milestone_overdue';

  bool get isTaskReminder => kind == 'task_overdue' || kind == 'task_due_soon';

  bool get isMilestoneReminder =>
      kind == 'milestone_due_soon' || kind == 'milestone_overdue';

  bool get isRecognizedSourceKind => isTaskReminder || isMilestoneReminder;

  bool get isMilestone => isMilestoneReminder;

  String get kindLabel {
    switch (kind) {
      case 'task_overdue':
        return 'Task overdue';
      case 'task_due_soon':
        return 'Task due soon';
      case 'milestone_overdue':
        return 'Milestone overdue';
      case 'milestone_due_soon':
        return 'Milestone due soon';
      default:
        return 'Reminder';
    }
  }

  ReminderItem copyWith({bool? isRead, DateTime? readAt}) {
    return ReminderItem(
      id: id,
      kind: kind,
      sourceId: sourceId,
      teamId: teamId,
      title: title,
      dueAt: dueAt,
      isRead: isRead ?? this.isRead,
      readAt: readAt ?? this.readAt,
    );
  }

  factory ReminderItem.fromJson(Map<String, dynamic> json) {
    return ReminderItem(
      id: json['id'] as String,
      kind: json['kind'] as String,
      sourceId: json['source_id'] as String,
      teamId: json['team_id'] as String,
      title: json['title'] as String,
      dueAt: DateTime.parse(json['due_at'] as String).toUtc(),
      isRead: (json['is_read'] as bool?) ?? false,
      readAt: json['read_at'] != null
          ? DateTime.parse(json['read_at'] as String).toUtc()
          : null,
    );
  }
}

class MarkReminderReadResponse {
  const MarkReminderReadResponse({
    required this.status,
    required this.reminderId,
    required this.readAt,
  });

  final String status;
  final String reminderId;
  final DateTime readAt;

  factory MarkReminderReadResponse.fromJson(Map<String, dynamic> json) {
    return MarkReminderReadResponse(
      status: (json['status'] as String?) ?? 'ok',
      reminderId: json['reminder_id'] as String,
      readAt: DateTime.parse(json['read_at'] as String).toUtc(),
    );
  }
}
