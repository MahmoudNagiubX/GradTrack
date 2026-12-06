enum DeadlineStatus {
  scheduled,
  dueSoon,
  overdue;

  static DeadlineStatus fromApi(String value) {
    switch (value) {
      case 'due_soon':
        return DeadlineStatus.dueSoon;
      case 'overdue':
        return DeadlineStatus.overdue;
      case 'scheduled':
      default:
        return DeadlineStatus.scheduled;
    }
  }

  String get label {
    switch (this) {
      case DeadlineStatus.scheduled:
        return 'Scheduled';
      case DeadlineStatus.dueSoon:
        return 'Due soon';
      case DeadlineStatus.overdue:
        return 'Overdue';
    }
  }
}

class Milestone {
  const Milestone({
    required this.id,
    required this.teamId,
    required this.name,
    required this.description,
    required this.dueAt,
    required this.deadlineStatus,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String teamId;
  final String name;
  final String? description;
  final DateTime dueAt;
  final DeadlineStatus deadlineStatus;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory Milestone.fromJson(Map<String, dynamic> json) {
    return Milestone(
      id: json['id'] as String,
      teamId: json['team_id'] as String,
      name: json['name'] as String,
      description: json['description'] as String?,
      dueAt: DateTime.parse(json['due_at'] as String).toUtc(),
      deadlineStatus: DeadlineStatus.fromApi(json['deadline_status'] as String),
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
      updatedAt: DateTime.parse(json['updated_at'] as String).toUtc(),
    );
  }
}
