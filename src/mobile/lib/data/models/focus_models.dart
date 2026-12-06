enum FocusSessionState {
  running,
  paused,
  finished;

  static FocusSessionState fromApi(String value) {
    switch (value) {
      case 'paused':
        return FocusSessionState.paused;
      case 'finished':
        return FocusSessionState.finished;
      case 'running':
      default:
        return FocusSessionState.running;
    }
  }

  String get label {
    switch (this) {
      case FocusSessionState.running:
        return 'Running';
      case FocusSessionState.paused:
        return 'Paused';
      case FocusSessionState.finished:
        return 'Finished';
    }
  }
}

class FocusSession {
  FocusSession({
    required this.id,
    required this.userId,
    required this.taskId,
    required this.state,
    required this.startedAt,
    required this.pausedAt,
    required this.finishedAt,
    required this.activeDurationMicroseconds,
    required this.activeDurationSeconds,
    required this.createdAt,
    required this.updatedAt,
    DateTime? fetchedAtUtc,
  }) : fetchedAtUtc = fetchedAtUtc ?? DateTime.now().toUtc();

  final String id;
  final String userId;
  final String? taskId;
  final FocusSessionState state;
  final DateTime startedAt;
  final DateTime? pausedAt;
  final DateTime? finishedAt;
  final int activeDurationMicroseconds;
  final double activeDurationSeconds;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime fetchedAtUtc;

  /// Calculates elapsed duration using server-provided base active duration
  /// plus live local elapsed delta only while state == running.
  Duration currentActiveDuration(DateTime nowUtc) {
    final base = Duration(microseconds: activeDurationMicroseconds);
    if (state != FocusSessionState.running) {
      return base;
    }
    final delta = nowUtc.difference(fetchedAtUtc);
    if (delta.isNegative) return base;
    return base + delta;
  }

  factory FocusSession.fromJson(Map<String, dynamic> json) {
    return FocusSession(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      taskId: json['task_id'] as String?,
      state: FocusSessionState.fromApi(json['state'] as String),
      startedAt: DateTime.parse(json['started_at'] as String).toUtc(),
      pausedAt: json['paused_at'] != null
          ? DateTime.parse(json['paused_at'] as String).toUtc()
          : null,
      finishedAt: json['finished_at'] != null
          ? DateTime.parse(json['finished_at'] as String).toUtc()
          : null,
      activeDurationMicroseconds: (json['active_duration_microseconds'] as num)
          .toInt(),
      activeDurationSeconds: (json['active_duration_seconds'] as num)
          .toDouble(),
      createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
      updatedAt: DateTime.parse(json['updated_at'] as String).toUtc(),
      fetchedAtUtc: DateTime.now().toUtc(),
    );
  }
}
