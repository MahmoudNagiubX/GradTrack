enum TaskStatus {
  todo,
  inProgress,
  done;

  String get apiValue {
    switch (this) {
      case TaskStatus.todo:
        return 'todo';
      case TaskStatus.inProgress:
        return 'in_progress';
      case TaskStatus.done:
        return 'done';
    }
  }

  String get label {
    switch (this) {
      case TaskStatus.todo:
        return 'To do';
      case TaskStatus.inProgress:
        return 'In progress';
      case TaskStatus.done:
        return 'Done';
    }
  }

  static TaskStatus fromApi(String value) {
    switch (value) {
      case 'in_progress':
        return TaskStatus.inProgress;
      case 'done':
        return TaskStatus.done;
      case 'todo':
      default:
        return TaskStatus.todo;
    }
  }
}

enum TaskPriority {
  low,
  medium,
  high;

  String get apiValue => name;

  String get label {
    switch (this) {
      case TaskPriority.low:
        return 'Low';
      case TaskPriority.medium:
        return 'Medium';
      case TaskPriority.high:
        return 'High';
    }
  }

  static TaskPriority fromApi(String value) {
    switch (value) {
      case 'high':
        return TaskPriority.high;
      case 'low':
        return TaskPriority.low;
      case 'medium':
      default:
        return TaskPriority.medium;
    }
  }
}

class TaskItem {
  const TaskItem({
    required this.id,
    required this.teamId,
    required this.title,
    required this.description,
    required this.status,
    required this.priority,
    required this.createdBy,
    required this.assigneeId,
    required this.updatedBy,
    required this.completedBy,
    required this.dueAt,
    required this.estimatedMinutes,
    required this.milestoneId,
    required this.parentTaskId,
    required this.completedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String teamId;
  final String title;
  final String? description;
  final TaskStatus status;
  final TaskPriority priority;
  final String createdBy;
  final String assigneeId;
  final String updatedBy;
  final String? completedBy;
  final DateTime? dueAt;
  final int? estimatedMinutes;
  final String? milestoneId;
  final String? parentTaskId;
  final DateTime? completedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isDone => status == TaskStatus.done;

  bool isOverdueAt(DateTime nowUtc) {
    if (isDone || dueAt == null) return false;
    return nowUtc.isAfter(dueAt!);
  }

  factory TaskItem.fromJson(Map<String, dynamic> json) {
    return TaskItem(
      id: json['id'] as String,
      teamId: json['team_id'] as String,
      title: json['title'] as String,
      description: json['description'] as String?,
      status: TaskStatus.fromApi(json['status'] as String),
      priority: TaskPriority.fromApi(json['priority'] as String),
      createdBy: json['created_by'] as String,
      assigneeId: json['assignee_id'] as String,
      updatedBy: json['updated_by'] as String,
      completedBy: json['completed_by'] as String?,
      dueAt: json['due_at'] != null
          ? DateTime.parse(json['due_at'] as String).toUtc()
          : null,
      estimatedMinutes: (json['estimated_minutes'] as num?)?.toInt(),
      milestoneId: json['milestone_id'] as String?,
      parentTaskId: json['parent_task_id'] as String?,
      completedAt: json['completed_at'] != null
          ? DateTime.parse(json['completed_at'] as String).toUtc()
          : null,
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
      updatedAt: DateTime.parse(json['updated_at'] as String).toUtc(),
    );
  }
}

class TaskChecklistItem {
  const TaskChecklistItem({
    required this.id,
    required this.taskId,
    required this.itemText,
    required this.isDone,
    required this.createdBy,
    required this.completedBy,
    required this.completedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String taskId;
  final String itemText;
  final bool isDone;
  final String createdBy;
  final String? completedBy;
  final DateTime? completedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory TaskChecklistItem.fromJson(Map<String, dynamic> json) {
    return TaskChecklistItem(
      id: json['id'] as String,
      taskId: json['task_id'] as String,
      itemText: json['item_text'] as String,
      isDone: (json['is_done'] as bool?) ?? false,
      createdBy: json['created_by'] as String,
      completedBy: json['completed_by'] as String?,
      completedAt: json['completed_at'] != null
          ? DateTime.parse(json['completed_at'] as String).toUtc()
          : null,
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
      updatedAt: DateTime.parse(json['updated_at'] as String).toUtc(),
    );
  }
}

class TaskDetail {
  const TaskDetail({
    required this.task,
    required this.checklistItems,
    required this.subtasks,
  });

  final TaskItem task;
  final List<TaskChecklistItem> checklistItems;
  final List<TaskItem> subtasks;

  factory TaskDetail.fromJson(Map<String, dynamic> json) {
    final rawChecklist =
        (json['checklist_items'] as List<dynamic>?) ?? const [];
    final rawSubtasks = (json['subtasks'] as List<dynamic>?) ?? const [];
    return TaskDetail(
      task: TaskItem.fromJson(json),
      checklistItems: rawChecklist
          .map((e) => TaskChecklistItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      subtasks: rawSubtasks
          .map((e) => TaskItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class TaskActivity {
  const TaskActivity({
    required this.id,
    required this.taskId,
    required this.actorId,
    required this.actorName,
    required this.eventType,
    required this.oldValue,
    required this.newValue,
    required this.details,
    required this.createdAt,
  });

  final String id;
  final String taskId;
  final String actorId;
  final String actorName;
  final String eventType;
  final String? oldValue;
  final String? newValue;
  final String? details;
  final DateTime createdAt;

  factory TaskActivity.fromJson(Map<String, dynamic> json) {
    return TaskActivity(
      id: json['id'] as String,
      taskId: json['task_id'] as String,
      actorId: json['actor_id'] as String,
      actorName: json['actor_name'] as String,
      eventType: json['event_type'] as String,
      oldValue: json['old_value'] as String?,
      newValue: json['new_value'] as String?,
      details: json['details'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
    );
  }
}

class TaskComment {
  const TaskComment({
    required this.id,
    required this.taskId,
    required this.authorId,
    required this.authorName,
    required this.content,
    required this.createdAt,
  });

  final String id;
  final String taskId;
  final String authorId;
  final String authorName;
  final String content;
  final DateTime createdAt;

  factory TaskComment.fromJson(Map<String, dynamic> json) {
    return TaskComment(
      id: json['id'] as String,
      taskId: json['task_id'] as String,
      authorId: json['author_id'] as String,
      authorName: json['author_name'] as String,
      content: json['content'] as String,
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
    );
  }
}

class TaskAttachment {
  const TaskAttachment({
    required this.id,
    required this.taskId,
    required this.uploaderId,
    required this.uploaderName,
    required this.originalFilename,
    required this.fileSizeBytes,
    required this.mediaType,
    required this.createdAt,
  });

  final String id;
  final String taskId;
  final String uploaderId;
  final String uploaderName;
  final String originalFilename;
  final int fileSizeBytes;
  final String mediaType;
  final DateTime createdAt;

  factory TaskAttachment.fromJson(Map<String, dynamic> json) {
    return TaskAttachment(
      id: json['id'] as String,
      taskId: json['task_id'] as String,
      uploaderId: json['uploader_id'] as String,
      uploaderName: json['uploader_name'] as String,
      originalFilename: json['original_filename'] as String,
      fileSizeBytes: (json['file_size_bytes'] as num).toInt(),
      mediaType: json['media_type'] as String,
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
    );
  }
}
