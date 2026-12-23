import 'milestone_models.dart';
import 'submission_models.dart';
import 'task_models.dart';

class TaskProgressCounts {
  const TaskProgressCounts({
    required this.total,
    required this.todo,
    required this.inProgress,
    required this.done,
    required this.overdue,
  });

  final int total;
  final int todo;
  final int inProgress;
  final int done;
  final int overdue;

  factory TaskProgressCounts.fromJson(Map<String, dynamic> json) {
    return TaskProgressCounts(
      total: (json['total'] as num).toInt(),
      todo: (json['todo'] as num).toInt(),
      inProgress: (json['in_progress'] as num).toInt(),
      done: (json['done'] as num).toInt(),
      overdue: (json['overdue'] as num).toInt(),
    );
  }
}

class AssigneeTaskProgress {
  const AssigneeTaskProgress({
    required this.assigneeId,
    required this.assigneeName,
    required this.total,
    required this.todo,
    required this.inProgress,
    required this.done,
    required this.overdue,
  });

  final String assigneeId;
  final String assigneeName;
  final int total;
  final int todo;
  final int inProgress;
  final int done;
  final int overdue;

  factory AssigneeTaskProgress.fromJson(Map<String, dynamic> json) {
    return AssigneeTaskProgress(
      assigneeId: json['assignee_id'] as String,
      assigneeName: json['assignee_name'] as String,
      total: (json['total'] as num).toInt(),
      todo: (json['todo'] as num).toInt(),
      inProgress: (json['in_progress'] as num).toInt(),
      done: (json['done'] as num).toInt(),
      overdue: (json['overdue'] as num).toInt(),
    );
  }
}

class MilestoneProgressCounts {
  const MilestoneProgressCounts({
    required this.total,
    required this.scheduled,
    required this.dueSoon,
    required this.overdue,
    required this.notSubmitted,
    required this.pendingReview,
    required this.returned,
    required this.approved,
  });

  final int total;
  final int scheduled;
  final int dueSoon;
  final int overdue;
  final int notSubmitted;
  final int pendingReview;
  final int returned;
  final int approved;

  factory MilestoneProgressCounts.fromJson(Map<String, dynamic> json) {
    return MilestoneProgressCounts(
      total: (json['total'] as num).toInt(),
      scheduled: (json['scheduled'] as num).toInt(),
      dueSoon: (json['due_soon'] as num).toInt(),
      overdue: (json['overdue'] as num).toInt(),
      notSubmitted: (json['not_submitted'] as num).toInt(),
      pendingReview: (json['pending_review'] as num).toInt(),
      returned: (json['returned'] as num).toInt(),
      approved: (json['approved'] as num).toInt(),
    );
  }
}

class UpcomingDeadlineItem {
  const UpcomingDeadlineItem({
    required this.kind,
    required this.id,
    required this.title,
    required this.dueAt,
    this.status,
    this.priority,
    this.assigneeId,
    this.deadlineStatus,
    this.reviewStatus,
  });

  final String kind; // 'task' | 'milestone'
  final String id;
  final String title;
  final DateTime dueAt;
  final TaskStatus? status;
  final TaskPriority? priority;
  final String? assigneeId;
  final DeadlineStatus? deadlineStatus;
  final ReviewStatus? reviewStatus;

  bool get isMilestone => kind == 'milestone';

  factory UpcomingDeadlineItem.fromJson(Map<String, dynamic> json) {
    return UpcomingDeadlineItem(
      kind: json['kind'] as String,
      id: json['id'] as String,
      title: json['title'] as String,
      dueAt: DateTime.parse(json['due_at'] as String).toUtc(),
      status: json['status'] != null
          ? TaskStatus.fromApi(json['status'] as String)
          : null,
      priority: json['priority'] != null
          ? TaskPriority.fromApi(json['priority'] as String)
          : null,
      assigneeId: json['assignee_id'] as String?,
      deadlineStatus: json['deadline_status'] != null
          ? DeadlineStatus.fromApi(json['deadline_status'] as String)
          : null,
      reviewStatus: json['review_status'] != null
          ? ReviewStatus.fromApi(json['review_status'] as String)
          : null,
    );
  }
}

class TeamProgressSummary {
  const TeamProgressSummary({
    required this.teamId,
    required this.teamName,
    required this.asOf,
    required this.tasks,
    required this.tasksByAssignee,
    required this.milestones,
    required this.lateSubmissions,
    required this.upcoming,
  });

  final String teamId;
  final String teamName;
  final DateTime asOf;
  final TaskProgressCounts tasks;
  final List<AssigneeTaskProgress> tasksByAssignee;
  final MilestoneProgressCounts milestones;
  final int lateSubmissions;
  final List<UpcomingDeadlineItem> upcoming;

  /// Computes overall progress ratio from real backend milestone & task counts.
  double get overallRatio {
    final hasMilestones = milestones.total > 0;
    final hasTasks = tasks.total > 0;
    if (!hasMilestones && !hasTasks) return 0.0;
    if (hasMilestones && hasTasks) {
      final msRatio = milestones.approved / milestones.total;
      final taskRatio = tasks.done / tasks.total;
      return (msRatio * 0.6 + taskRatio * 0.4).clamp(0.0, 1.0);
    }
    if (hasMilestones) {
      return (milestones.approved / milestones.total).clamp(0.0, 1.0);
    }
    return (tasks.done / tasks.total).clamp(0.0, 1.0);
  }

  int get overallPercent => (overallRatio * 100).round();

  factory TeamProgressSummary.fromJson(Map<String, dynamic> json) {
    final rawByAssignee =
        (json['tasks_by_assignee'] as List<dynamic>?) ?? const [];
    final rawUpcoming = (json['upcoming'] as List<dynamic>?) ?? const [];
    return TeamProgressSummary(
      teamId: json['team_id'] as String,
      teamName: json['team_name'] as String,
      asOf: DateTime.parse(json['as_of'] as String).toUtc(),
      tasks: TaskProgressCounts.fromJson(json['tasks'] as Map<String, dynamic>),
      tasksByAssignee: rawByAssignee
          .map((e) => AssigneeTaskProgress.fromJson(e as Map<String, dynamic>))
          .toList(),
      milestones: MilestoneProgressCounts.fromJson(
        json['milestones'] as Map<String, dynamic>,
      ),
      lateSubmissions: (json['late_submissions'] as num).toInt(),
      upcoming: rawUpcoming
          .map((e) => UpcomingDeadlineItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

sealed class CalendarItem {
  const CalendarItem({
    required this.id,
    required this.teamId,
    required this.title,
    required this.dueAt,
  });

  final String id;
  final String teamId;
  final String title;
  final DateTime dueAt;

  factory CalendarItem.fromJson(Map<String, dynamic> json) {
    final kind = json['kind'] as String;
    if (kind == 'milestone') {
      return CalendarMilestoneItem.fromJson(json);
    }
    return CalendarTaskItem.fromJson(json);
  }
}

class CalendarTaskItem extends CalendarItem {
  const CalendarTaskItem({
    required super.id,
    required super.teamId,
    required super.title,
    required super.dueAt,
    required this.status,
    required this.priority,
    required this.assigneeId,
    this.milestoneId,
    this.parentTaskId,
  });

  final TaskStatus status;
  final TaskPriority priority;
  final String assigneeId;
  final String? milestoneId;
  final String? parentTaskId;

  factory CalendarTaskItem.fromJson(Map<String, dynamic> json) {
    return CalendarTaskItem(
      id: json['id'] as String,
      teamId: json['team_id'] as String,
      title: json['title'] as String,
      dueAt: DateTime.parse(json['due_at'] as String).toUtc(),
      status: TaskStatus.fromApi(json['status'] as String),
      priority: TaskPriority.fromApi(json['priority'] as String),
      assigneeId: json['assignee_id'] as String,
      milestoneId: json['milestone_id'] as String?,
      parentTaskId: json['parent_task_id'] as String?,
    );
  }
}

class CalendarMilestoneItem extends CalendarItem {
  const CalendarMilestoneItem({
    required super.id,
    required super.teamId,
    required super.title,
    required super.dueAt,
    required this.deadlineStatus,
    required this.reviewStatus,
  });

  final DeadlineStatus deadlineStatus;
  final ReviewStatus reviewStatus;

  /// An approved milestone is finished, so its deadline no longer matters.
  bool get isOverdue =>
      deadlineStatus == DeadlineStatus.overdue &&
      reviewStatus != ReviewStatus.approved;

  bool get isDueSoon =>
      deadlineStatus == DeadlineStatus.dueSoon &&
      reviewStatus != ReviewStatus.approved;

  factory CalendarMilestoneItem.fromJson(Map<String, dynamic> json) {
    return CalendarMilestoneItem(
      id: json['id'] as String,
      teamId: json['team_id'] as String,
      title: json['title'] as String,
      dueAt: DateTime.parse(json['due_at'] as String).toUtc(),
      deadlineStatus: DeadlineStatus.fromApi(json['deadline_status'] as String),
      reviewStatus: ReviewStatus.fromApi(json['review_status'] as String),
    );
  }
}
