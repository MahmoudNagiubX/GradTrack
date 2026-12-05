import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/motion/gt_motion.dart';
import '../core/network/api_error.dart';
import '../data/models/focus_models.dart';
import '../data/models/milestone_models.dart';
import '../data/models/notification_models.dart';
import '../data/models/progress_models.dart';
import '../data/models/submission_models.dart';
import '../data/models/task_models.dart';
import 'session_controller.dart';

class TaskUndoEntry {
  const TaskUndoEntry({
    required this.taskId,
    required this.taskTitle,
    required this.previousStatus,
    required this.teamDoneCount,
    required this.teamTotalCount,
  });

  final String taskId;
  final String taskTitle;
  final TaskStatus previousStatus;
  final int teamDoneCount;
  final int teamTotalCount;
}

/// Manages team-scoped dashboard progress, milestones, submissions, tasks,
/// calendar events, reminders, and personal focus sessions.
class WorkspaceController extends ChangeNotifier {
  WorkspaceController(this._session);

  final SessionController _session;

  String? _loadedTeamId;
  bool _isLoading = false;
  String? _errorMessage;

  TeamProgressSummary? _progress;
  List<Milestone> _milestones = const [];
  Map<String, List<SubmissionVersion>> _submissionsByMilestone = const {};
  Map<String, SupervisorReview?> _latestReviewsByMilestone = const {};
  List<TaskItem> _tasks = const [];
  List<ReminderItem> _reminders = const [];
  List<CalendarItem> _calendarItems = const [];
  List<FocusSession> _focusSessions = const [];

  final Set<String> _busyTaskIds = <String>{};
  String? _selectedFocusSessionId;
  TaskUndoEntry? _undoEntry;
  Timer? _undoTimer;
  int _toastSequence = 0;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  TeamProgressSummary? get progress => _progress;
  List<Milestone> get milestones => _milestones;
  Map<String, List<SubmissionVersion>> get submissionsByMilestone =>
      _submissionsByMilestone;
  Map<String, SupervisorReview?> get latestReviewsByMilestone =>
      _latestReviewsByMilestone;
  List<TaskItem> get tasks => _tasks;
  List<ReminderItem> get reminders => _reminders;
  List<CalendarItem> get calendarItems => _calendarItems;
  List<FocusSession> get focusSessions => _focusSessions;
  TaskUndoEntry? get undoEntry => _undoEntry;
  int get toastSequence => _toastSequence;

  int get unreadReminderCount => _reminders.where((r) => !r.isRead).length;

  bool isTaskBusy(String taskId) => _busyTaskIds.contains(taskId);

  List<TaskItem> get myTasks {
    final userId = _session.currentUser?.id;
    if (userId == null) return const [];
    return _tasks.where((t) => t.assigneeId == userId).toList();
  }

  /// Returns whether the authenticated user can change [task]'s status per backend rules.
  bool canToggleTask(TaskItem task) {
    final user = _session.currentUser;
    if (user == null || !user.isStudent) return false;
    return _session.isCurrentUserTeamLeader || task.assigneeId == user.id;
  }

  /// Finds the primary "next milestone" for Student Home:
  /// prefers returned (changes requested), then earliest non-approved, then latest.
  Milestone? get featuredMilestone {
    if (_milestones.isEmpty) return null;
    for (final m in _milestones) {
      if (reviewStatusFor(m.id) == ReviewStatus.returned) return m;
    }
    for (final m in _milestones) {
      if (reviewStatusFor(m.id) != ReviewStatus.approved) return m;
    }
    return _milestones.last;
  }

  ReviewStatus reviewStatusFor(String milestoneId) {
    final versions = _submissionsByMilestone[milestoneId];
    if (versions == null || versions.isEmpty) {
      return ReviewStatus.notSubmitted;
    }
    return versions.last.reviewStatus;
  }

  SubmissionVersion? latestVersionFor(String milestoneId) {
    final versions = _submissionsByMilestone[milestoneId];
    if (versions == null || versions.isEmpty) return null;
    return versions.last;
  }

  List<FocusSession> get activeFocusSessions {
    return _focusSessions
        .where(
          (s) =>
              s.state == FocusSessionState.running ||
              s.state == FocusSessionState.paused,
        )
        .toList();
  }

  String? get selectedFocusSessionId => _selectedFocusSessionId;

  FocusSession? get activeFocusSession {
    final active = activeFocusSessions;
    if (active.isEmpty) return null;
    if (_selectedFocusSessionId != null) {
      for (final s in active) {
        if (s.id == _selectedFocusSessionId) return s;
      }
    }
    return active.first;
  }

  void selectFocusSession(String sessionId) {
    if (!activeFocusSessions.any((s) => s.id == sessionId)) return;
    if (_selectedFocusSessionId == sessionId) return;
    _selectedFocusSessionId = sessionId;
    notifyListeners();
  }

  Future<void> ensureLoaded({bool force = false}) async {
    final team = _session.selectedTeam;
    if (team == null) {
      clear();
      return;
    }
    if (!force && _loadedTeamId == team.id && _progress != null) {
      return;
    }
    await refreshAll();
  }

  void clear() {
    _loadedTeamId = null;
    _progress = null;
    _milestones = const [];
    _submissionsByMilestone = const {};
    _latestReviewsByMilestone = const {};
    _tasks = const [];
    _reminders = const [];
    _calendarItems = const [];
    _focusSessions = const [];
    _selectedFocusSessionId = null;
    _errorMessage = null;
    _dismissUndo();
    notifyListeners();
  }

  Future<void> refreshAll() async {
    final team = _session.selectedTeam;
    final user = _session.currentUser;
    if (team == null || user == null) return;

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final now = DateTime.now().toUtc();
      final startAt = DateTime.utc(
        now.year,
        now.month,
        now.day,
      ).subtract(const Duration(days: 14));
      final endAt = startAt.add(const Duration(days: 90));

      final results = await Future.wait<dynamic>([
        _session.progressRepository.getTeamProgress(team.id),
        _session.milestoneRepository.listMilestones(team.id),
        _session.taskRepository.listTasks(team.id),
        _session.progressRepository.getTeamCalendar(
          teamId: team.id,
          startAt: startAt,
          endAt: endAt,
        ),
        user.isStudent
            ? _session.notificationRepository.listNotifications()
            : Future.value(<ReminderItem>[]),
        user.isStudent
            ? _session.focusRepository.listSessions()
            : Future.value(<FocusSession>[]),
      ]);

      _loadedTeamId = team.id;
      _progress = results[0] as TeamProgressSummary;
      _milestones = results[1] as List<Milestone>;
      _tasks = results[2] as List<TaskItem>;
      _calendarItems = results[3] as List<CalendarItem>;
      _reminders = results[4] as List<ReminderItem>;
      _focusSessions = results[5] as List<FocusSession>;

      await _loadMilestoneDetails(team.id, _milestones);
    } on ApiException catch (e) {
      _errorMessage = e.message;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _loadMilestoneDetails(
    String teamId,
    List<Milestone> milestones,
  ) async {
    final subMap = <String, List<SubmissionVersion>>{};
    final reviewMap = <String, SupervisorReview?>{};
    await Future.wait(
      milestones.map((m) async {
        final versions = await _session.milestoneRepository.listSubmissions(
          teamId: teamId,
          milestoneId: m.id,
        );
        subMap[m.id] = versions;
        if (versions.isNotEmpty) {
          final latest = versions.last;
          if (latest.reviewStatus != ReviewStatus.pendingReview) {
            reviewMap[m.id] = await _session.milestoneRepository.getReview(
              teamId: teamId,
              milestoneId: m.id,
              versionId: latest.id,
            );
          }
        }
      }),
    );
    _submissionsByMilestone = subMap;
    _latestReviewsByMilestone = reviewMap;
  }

  Future<void> refreshMilestone(String milestoneId) async {
    final team = _session.selectedTeam;
    if (team == null) return;
    final versions = await _session.milestoneRepository.listSubmissions(
      teamId: team.id,
      milestoneId: milestoneId,
    );
    final updatedSubs = Map<String, List<SubmissionVersion>>.from(
      _submissionsByMilestone,
    )..[milestoneId] = versions;
    final updatedReviews = Map<String, SupervisorReview?>.from(
      _latestReviewsByMilestone,
    );
    if (versions.isNotEmpty &&
        versions.last.reviewStatus != ReviewStatus.pendingReview) {
      updatedReviews[milestoneId] = await _session.milestoneRepository
          .getReview(
            teamId: team.id,
            milestoneId: milestoneId,
            versionId: versions.last.id,
          );
    } else {
      updatedReviews[milestoneId] = null;
    }
    _submissionsByMilestone = updatedSubs;
    _latestReviewsByMilestone = updatedReviews;
    _progress = await _session.progressRepository.getTeamProgress(team.id);
    notifyListeners();
  }

  Future<TaskItem> setTaskStatus(TaskItem task, TaskStatus newStatus) async {
    final team = _session.selectedTeam;
    if (team == null) {
      throw const ApiException(message: 'No active team selected.');
    }
    if (!canToggleTask(task)) {
      throw const ApiException(
        statusCode: 403,
        message: 'Only the task assignee or team leader can update status.',
      );
    }
    if (task.status == newStatus) return task;

    final previousStatus = task.status;
    _busyTaskIds.add(task.id);
    notifyListeners();

    try {
      final updated = await _session.taskRepository.updateTaskStatus(
        teamId: team.id,
        taskId: task.id,
        status: newStatus,
      );
      _tasks = _tasks.map((t) => t.id == task.id ? updated : t).toList();
      _progress = await _session.progressRepository.getTeamProgress(team.id);
      if (_session.currentUser?.isStudent ?? false) {
        _reminders = await _session.notificationRepository.listNotifications();
      }

      if (newStatus == TaskStatus.done) {
        final doneCount =
            _progress?.tasks.done ?? _tasks.where((t) => t.isDone).length;
        final totalCount = _progress?.tasks.total ?? _tasks.length;
        _showUndo(
          TaskUndoEntry(
            taskId: updated.id,
            taskTitle: updated.title,
            previousStatus: previousStatus,
            teamDoneCount: doneCount,
            teamTotalCount: totalCount,
          ),
        );
      } else if (_undoEntry?.taskId == updated.id) {
        _dismissUndo();
      }
      return updated;
    } finally {
      _busyTaskIds.remove(task.id);
      notifyListeners();
    }
  }

  Future<void> undoLastCompletion() async {
    final entry = _undoEntry;
    if (entry == null) return;
    _dismissUndo();
    notifyListeners();

    TaskItem? task;
    for (final t in _tasks) {
      if (t.id == entry.taskId) {
        task = t;
        break;
      }
    }
    if (task == null) return;
    await setTaskStatus(task, entry.previousStatus);
  }

  void dismissUndoToast() {
    _dismissUndo();
    notifyListeners();
  }

  void _showUndo(TaskUndoEntry entry) {
    _undoTimer?.cancel();
    _undoEntry = entry;
    _toastSequence++;
    _undoTimer = Timer(GtMotion.undoToastDuration, () {
      _undoEntry = null;
      notifyListeners();
    });
  }

  void _dismissUndo() {
    _undoTimer?.cancel();
    _undoTimer = null;
    _undoEntry = null;
  }

  Future<TaskItem> createTask({
    required String title,
    required String assigneeId,
    String? description,
    TaskPriority priority = TaskPriority.medium,
    DateTime? dueAt,
    int? estimatedMinutes,
    String? milestoneId,
  }) async {
    final team = _session.selectedTeam;
    if (team == null) {
      throw const ApiException(message: 'No active team selected.');
    }
    final created = await _session.taskRepository.createTask(
      teamId: team.id,
      title: title,
      assigneeId: assigneeId,
      description: description,
      priority: priority,
      dueAt: dueAt,
      estimatedMinutes: estimatedMinutes,
      milestoneId: milestoneId,
    );
    _tasks = [..._tasks, created];
    _progress = await _session.progressRepository.getTeamProgress(team.id);
    if (_session.currentUser?.isStudent ?? false) {
      _reminders = await _session.notificationRepository.listNotifications();
    }
    notifyListeners();
    return created;
  }

  Future<SubmissionVersion> submitLink({
    required String milestoneId,
    required String url,
    required bool isRevision,
  }) async {
    final team = _session.selectedTeam;
    if (team == null) {
      throw const ApiException(message: 'No active team selected.');
    }
    final version = await _session.milestoneRepository.submitLink(
      teamId: team.id,
      milestoneId: milestoneId,
      url: url,
      isRevision: isRevision,
    );
    await refreshMilestone(milestoneId);
    if (_session.currentUser?.isStudent ?? false) {
      _reminders = await _session.notificationRepository.listNotifications();
      notifyListeners();
    }
    return version;
  }

  Future<SubmissionVersion> submitFile({
    required String milestoneId,
    required String filename,
    required List<int> bytes,
    required bool isRevision,
  }) async {
    final team = _session.selectedTeam;
    if (team == null) {
      throw const ApiException(message: 'No active team selected.');
    }
    final version = await _session.milestoneRepository.submitFile(
      teamId: team.id,
      milestoneId: milestoneId,
      filename: filename,
      bytes: bytes,
      isRevision: isRevision,
    );
    await refreshMilestone(milestoneId);
    if (_session.currentUser?.isStudent ?? false) {
      _reminders = await _session.notificationRepository.listNotifications();
      notifyListeners();
    }
    return version;
  }

  Future<void> markReminderRead(String reminderId) async {
    final receipt = await _session.notificationRepository.markRead(reminderId);
    _reminders = _reminders
        .map(
          (r) => r.id == reminderId
              ? r.copyWith(isRead: true, readAt: receipt.readAt)
              : r,
        )
        .toList();
    notifyListeners();
  }

  Future<void> refreshReminders() async {
    if (!(_session.currentUser?.isStudent ?? false)) return;
    _reminders = await _session.notificationRepository.listNotifications();
    notifyListeners();
  }

  Future<FocusSession> startFocusSession({String? taskId}) async {
    final created = await _session.focusRepository.startSession(taskId: taskId);
    _focusSessions = [created, ..._focusSessions];
    _selectedFocusSessionId = created.id;
    notifyListeners();
    return created;
  }

  Future<FocusSession> pauseFocusSession(String sessionId) async {
    final updated = await _session.focusRepository.pauseSession(sessionId);
    _replaceFocusSession(updated);
    return updated;
  }

  Future<FocusSession> resumeFocusSession(String sessionId) async {
    final updated = await _session.focusRepository.resumeSession(sessionId);
    _replaceFocusSession(updated);
    return updated;
  }

  Future<FocusSession> finishFocusSession(String sessionId) async {
    final updated = await _session.focusRepository.finishSession(sessionId);
    if (_selectedFocusSessionId == sessionId) {
      _selectedFocusSessionId = null;
    }
    _replaceFocusSession(updated);
    return updated;
  }

  Future<void> refreshFocusSessions() async {
    if (!(_session.currentUser?.isStudent ?? false)) return;
    _focusSessions = await _session.focusRepository.listSessions();
    notifyListeners();
  }

  void _replaceFocusSession(FocusSession updated) {
    _focusSessions = _focusSessions
        .map((s) => s.id == updated.id ? updated : s)
        .toList();
    notifyListeners();
  }

  String memberName(String userId) {
    final team = _session.selectedTeam;
    if (team == null) return 'Team member';
    return team.memberById(userId)?.displayName ?? 'Team member';
  }

  @override
  void dispose() {
    _undoTimer?.cancel();
    super.dispose();
  }
}
