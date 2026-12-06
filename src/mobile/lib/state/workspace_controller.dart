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
  WorkspaceController(this._session) {
    _syncSessionTracking();
    _session.addListener(_handleSessionChanged);
  }

  final SessionController _session;

  bool _isDisposed = false;
  int _trackedAuthEpoch = -1;
  String? _trackedUserId;
  String? _trackedTeamId;

  int _userGeneration = 0;
  int _teamGeneration = 0;
  int _teamRefreshGeneration = 0;
  int _calendarGeneration = 0;
  int _remindersGeneration = 0;
  int _focusGeneration = 0;
  final Map<String, int> _milestoneRefreshGenerations = <String, int>{};

  int? _loadedAuthEpoch;
  String? _loadedUserId;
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
  DateTime? _calendarWindowStart;
  DateTime? _calendarWindowEnd;
  DateTime? _loadedCalendarMonth;
  List<CalendarItem> _monthCalendarItems = const [];
  bool _isCalendarLoading = false;
  String? _calendarError;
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
  bool get isCalendarLoading => _isCalendarLoading;
  String? get calendarError => _calendarError;
  DateTime? get loadedCalendarMonth => _loadedCalendarMonth;
  List<FocusSession> get focusSessions => _focusSessions;

  bool coversCalendarMonth(DateTime localMonth) {
    final normalized = DateTime(localMonth.year, localMonth.month);
    if (_loadedCalendarMonth == normalized) return true;
    final start = _calendarWindowStart;
    final end = _calendarWindowEnd;
    if (start == null || end == null) return false;
    final monthStart = DateTime(normalized.year, normalized.month).toUtc();
    final monthEnd = DateTime(normalized.year, normalized.month + 1).toUtc();
    return !monthStart.isBefore(start) && !monthEnd.isAfter(end);
  }

  List<CalendarItem> calendarItemsForMonth(DateTime localMonth) {
    final normalized = DateTime(localMonth.year, localMonth.month);
    if (_loadedCalendarMonth == normalized) {
      return _monthCalendarItems;
    }
    return _calendarItems
        .where((item) {
          final local = item.dueAt.toLocal();
          return local.year == normalized.year &&
              local.month == normalized.month;
        })
        .toList(growable: false);
  }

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

  void _syncSessionTracking() {
    _trackedAuthEpoch = _session.authEpoch;
    _trackedUserId = _session.currentUser?.id;
    _trackedTeamId = _session.selectedTeam?.id;
  }

  void _handleSessionChanged() {
    if (_isDisposed) return;

    final user = _session.currentUser;
    final userId = user?.id;
    final teamId = _session.selectedTeam?.id;
    final authEpoch = _session.authEpoch;

    final userOrSessionChanged =
        user == null ||
        !user.isStudent ||
        authEpoch != _trackedAuthEpoch ||
        userId != _trackedUserId;

    if (userOrSessionChanged) {
      _trackedAuthEpoch = authEpoch;
      _trackedUserId = userId;
      _trackedTeamId = teamId;
      _clearAllState(notify: true);
      return;
    }

    if (teamId != _trackedTeamId) {
      _trackedTeamId = teamId;
      _clearTeamScopedState(notify: true);
    }
  }

  bool _isSameUserContext({
    required int authEpoch,
    required String? userId,
    required int userGen,
  }) {
    if (_isDisposed) return false;
    final user = _session.currentUser;
    return user != null &&
        user.isStudent &&
        userId != null &&
        user.id == userId &&
        _session.authEpoch == authEpoch &&
        _userGeneration == userGen;
  }

  bool _isSameTeamContext({
    required int authEpoch,
    required String userId,
    required String teamId,
    required int userGen,
    required int teamGen,
  }) {
    if (!_isSameUserContext(
      authEpoch: authEpoch,
      userId: userId,
      userGen: userGen,
    )) {
      return false;
    }
    return _session.selectedTeam?.id == teamId && _teamGeneration == teamGen;
  }

  bool _isActiveTeamRefresh({
    required int authEpoch,
    required String userId,
    required String teamId,
    required int userGen,
    required int teamGen,
    required int refreshGen,
  }) {
    return _isSameTeamContext(
          authEpoch: authEpoch,
          userId: userId,
          teamId: teamId,
          userGen: userGen,
          teamGen: teamGen,
        ) &&
        _teamRefreshGeneration == refreshGen;
  }

  bool _isActiveMilestoneRefresh({
    required int authEpoch,
    required String userId,
    required String teamId,
    required int userGen,
    required int teamGen,
    required int refreshGen,
    required String milestoneId,
    required int milestoneGen,
  }) {
    return _isActiveTeamRefresh(
          authEpoch: authEpoch,
          userId: userId,
          teamId: teamId,
          userGen: userGen,
          teamGen: teamGen,
          refreshGen: refreshGen,
        ) &&
        _milestoneRefreshGenerations[milestoneId] == milestoneGen;
  }

  Future<void> ensureLoaded({bool force = false}) async {
    final user = _session.currentUser;
    final team = _session.selectedTeam;
    if (user == null || !user.isStudent || team == null) {
      clear();
      return;
    }
    if (!force &&
        _loadedAuthEpoch == _session.authEpoch &&
        _loadedUserId == user.id &&
        _loadedTeamId == team.id &&
        _progress != null) {
      return;
    }
    await refreshAll();
  }

  void clear() {
    _syncSessionTracking();
    _clearAllState(notify: true);
  }

  void _clearTeamScopedState({required bool notify}) {
    _teamGeneration++;
    _teamRefreshGeneration++;
    _calendarGeneration++;
    _milestoneRefreshGenerations.clear();
    _loadedAuthEpoch = null;
    _loadedUserId = null;
    _loadedTeamId = null;
    _isLoading = false;
    _errorMessage = null;
    _progress = null;
    _milestones = const [];
    _submissionsByMilestone = const {};
    _latestReviewsByMilestone = const {};
    _tasks = const [];
    _calendarItems = const [];
    _calendarWindowStart = null;
    _calendarWindowEnd = null;
    _loadedCalendarMonth = null;
    _monthCalendarItems = const [];
    _isCalendarLoading = false;
    _calendarError = null;
    _busyTaskIds.clear();
    _dismissUndo();
    if (notify && !_isDisposed) {
      notifyListeners();
    }
  }

  void _clearAllState({required bool notify}) {
    _userGeneration++;
    _remindersGeneration++;
    _focusGeneration++;
    _reminders = const [];
    _focusSessions = const [];
    _selectedFocusSessionId = null;
    _clearTeamScopedState(notify: false);
    if (notify && !_isDisposed) {
      notifyListeners();
    }
  }

  Future<void> refreshAll() async {
    final team = _session.selectedTeam;
    final user = _session.currentUser;
    if (team == null || user == null || !user.isStudent) return;

    final userId = user.id;
    final teamId = team.id;
    final authEpoch = _session.authEpoch;
    final userGen = _userGeneration;
    final teamGen = _teamGeneration;
    final refreshGen = ++_teamRefreshGeneration;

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
        _session.progressRepository.getTeamProgress(teamId),
        _session.milestoneRepository.listMilestones(teamId),
        _session.taskRepository.listTasks(teamId),
        _session.progressRepository.getTeamCalendar(
          teamId: teamId,
          startAt: startAt,
          endAt: endAt,
        ),
        _session.notificationRepository.listNotifications(),
        _session.focusRepository.listSessions(),
      ]);

      if (!_isActiveTeamRefresh(
        authEpoch: authEpoch,
        userId: userId,
        teamId: teamId,
        userGen: userGen,
        teamGen: teamGen,
        refreshGen: refreshGen,
      )) {
        return;
      }

      final loadedMilestones = results[1] as List<Milestone>;
      _loadedAuthEpoch = authEpoch;
      _loadedUserId = userId;
      _loadedTeamId = teamId;
      _progress = results[0] as TeamProgressSummary;
      _milestones = loadedMilestones;
      _tasks = results[2] as List<TaskItem>;
      _calendarItems = results[3] as List<CalendarItem>;
      _calendarWindowStart = startAt;
      _calendarWindowEnd = endAt;
      _calendarError = null;
      _reminders = results[4] as List<ReminderItem>;
      _focusSessions = results[5] as List<FocusSession>;

      await _loadMilestoneDetails(
        teamId: teamId,
        milestones: loadedMilestones,
        authEpoch: authEpoch,
        userId: userId,
        userGen: userGen,
        teamGen: teamGen,
        refreshGen: refreshGen,
      );
    } on ApiException catch (e) {
      if (_isActiveTeamRefresh(
        authEpoch: authEpoch,
        userId: userId,
        teamId: teamId,
        userGen: userGen,
        teamGen: teamGen,
        refreshGen: refreshGen,
      )) {
        _errorMessage = e.message;
      }
    } finally {
      if (_isActiveTeamRefresh(
        authEpoch: authEpoch,
        userId: userId,
        teamId: teamId,
        userGen: userGen,
        teamGen: teamGen,
        refreshGen: refreshGen,
      )) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> _loadMilestoneDetails({
    required String teamId,
    required List<Milestone> milestones,
    required int authEpoch,
    required String userId,
    required int userGen,
    required int teamGen,
    required int refreshGen,
  }) async {
    final subMap = <String, List<SubmissionVersion>>{};
    final reviewMap = <String, SupervisorReview?>{};
    await Future.wait(
      milestones.map((m) async {
        final versions = await _session.milestoneRepository.listSubmissions(
          teamId: teamId,
          milestoneId: m.id,
        );
        if (!_isActiveTeamRefresh(
          authEpoch: authEpoch,
          userId: userId,
          teamId: teamId,
          userGen: userGen,
          teamGen: teamGen,
          refreshGen: refreshGen,
        )) {
          return;
        }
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
    if (!_isActiveTeamRefresh(
      authEpoch: authEpoch,
      userId: userId,
      teamId: teamId,
      userGen: userGen,
      teamGen: teamGen,
      refreshGen: refreshGen,
    )) {
      return;
    }
    _submissionsByMilestone = subMap;
    _latestReviewsByMilestone = reviewMap;
  }

  Future<void> refreshMilestone(String milestoneId) async {
    final team = _session.selectedTeam;
    final user = _session.currentUser;
    if (team == null || user == null || !user.isStudent) return;

    final userId = user.id;
    final teamId = team.id;
    final authEpoch = _session.authEpoch;
    final userGen = _userGeneration;
    final teamGen = _teamGeneration;
    final refreshGen = _teamRefreshGeneration;
    final milestoneGen = (_milestoneRefreshGenerations[milestoneId] ?? 0) + 1;
    _milestoneRefreshGenerations[milestoneId] = milestoneGen;

    final versions = await _session.milestoneRepository.listSubmissions(
      teamId: teamId,
      milestoneId: milestoneId,
    );
    if (!_isActiveMilestoneRefresh(
      authEpoch: authEpoch,
      userId: userId,
      teamId: teamId,
      userGen: userGen,
      teamGen: teamGen,
      refreshGen: refreshGen,
      milestoneId: milestoneId,
      milestoneGen: milestoneGen,
    )) {
      return;
    }

    SupervisorReview? latestReview;
    if (versions.isNotEmpty &&
        versions.last.reviewStatus != ReviewStatus.pendingReview) {
      latestReview = await _session.milestoneRepository.getReview(
        teamId: teamId,
        milestoneId: milestoneId,
        versionId: versions.last.id,
      );
      if (!_isActiveMilestoneRefresh(
        authEpoch: authEpoch,
        userId: userId,
        teamId: teamId,
        userGen: userGen,
        teamGen: teamGen,
        refreshGen: refreshGen,
        milestoneId: milestoneId,
        milestoneGen: milestoneGen,
      )) {
        return;
      }
    }

    final progress = await _session.progressRepository.getTeamProgress(teamId);
    if (!_isActiveMilestoneRefresh(
      authEpoch: authEpoch,
      userId: userId,
      teamId: teamId,
      userGen: userGen,
      teamGen: teamGen,
      refreshGen: refreshGen,
      milestoneId: milestoneId,
      milestoneGen: milestoneGen,
    )) {
      return;
    }

    final updatedSubs = Map<String, List<SubmissionVersion>>.from(
      _submissionsByMilestone,
    )..[milestoneId] = versions;
    final updatedReviews = Map<String, SupervisorReview?>.from(
      _latestReviewsByMilestone,
    )..[milestoneId] = latestReview;

    _submissionsByMilestone = updatedSubs;
    _latestReviewsByMilestone = updatedReviews;
    _progress = progress;
    notifyListeners();
  }

  Future<TaskItem> setTaskStatus(TaskItem task, TaskStatus newStatus) async {
    final team = _session.selectedTeam;
    final user = _session.currentUser;
    if (team == null || user == null || !user.isStudent) {
      throw const ApiException(message: 'No active team selected.');
    }
    if (!canToggleTask(task)) {
      throw const ApiException(
        statusCode: 403,
        message: 'Only the task assignee or team leader can update status.',
      );
    }
    if (task.status == newStatus) return task;

    final userId = user.id;
    final teamId = team.id;
    final authEpoch = _session.authEpoch;
    final userGen = _userGeneration;
    final teamGen = _teamGeneration;
    final previousStatus = task.status;
    _busyTaskIds.add(task.id);
    notifyListeners();

    try {
      final updated = await _session.taskRepository.updateTaskStatus(
        teamId: teamId,
        taskId: task.id,
        status: newStatus,
      );
      if (!_isSameTeamContext(
        authEpoch: authEpoch,
        userId: userId,
        teamId: teamId,
        userGen: userGen,
        teamGen: teamGen,
      )) {
        return updated;
      }
      _tasks = _tasks.map((t) => t.id == task.id ? updated : t).toList();
      final progress = await _session.progressRepository.getTeamProgress(
        teamId,
      );
      if (!_isSameTeamContext(
        authEpoch: authEpoch,
        userId: userId,
        teamId: teamId,
        userGen: userGen,
        teamGen: teamGen,
      )) {
        return updated;
      }
      _progress = progress;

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

      final reminders = await _session.notificationRepository
          .listNotifications();
      if (_isSameUserContext(
        authEpoch: authEpoch,
        userId: userId,
        userGen: userGen,
      )) {
        _reminders = reminders;
      }
      return updated;
    } finally {
      if (_isSameTeamContext(
        authEpoch: authEpoch,
        userId: userId,
        teamId: teamId,
        userGen: userGen,
        teamGen: teamGen,
      )) {
        _busyTaskIds.remove(task.id);
        notifyListeners();
      }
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
      if (!_isDisposed) {
        notifyListeners();
      }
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
    final user = _session.currentUser;
    if (team == null || user == null || !user.isStudent) {
      throw const ApiException(message: 'No active team selected.');
    }
    final userId = user.id;
    final teamId = team.id;
    final authEpoch = _session.authEpoch;
    final userGen = _userGeneration;
    final teamGen = _teamGeneration;

    final created = await _session.taskRepository.createTask(
      teamId: teamId,
      title: title,
      assigneeId: assigneeId,
      description: description,
      priority: priority,
      dueAt: dueAt,
      estimatedMinutes: estimatedMinutes,
      milestoneId: milestoneId,
    );
    if (!_isSameTeamContext(
      authEpoch: authEpoch,
      userId: userId,
      teamId: teamId,
      userGen: userGen,
      teamGen: teamGen,
    )) {
      return created;
    }
    _tasks = [..._tasks, created];
    final progress = await _session.progressRepository.getTeamProgress(teamId);
    if (!_isSameTeamContext(
      authEpoch: authEpoch,
      userId: userId,
      teamId: teamId,
      userGen: userGen,
      teamGen: teamGen,
    )) {
      return created;
    }
    _progress = progress;
    final reminders = await _session.notificationRepository.listNotifications();
    if (_isSameUserContext(
      authEpoch: authEpoch,
      userId: userId,
      userGen: userGen,
    )) {
      _reminders = reminders;
    }
    if (!_isDisposed) {
      notifyListeners();
    }
    return created;
  }

  Future<TaskItem> updateTask({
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
    final team = _session.selectedTeam;
    final user = _session.currentUser;
    if (team == null || user == null || !user.isStudent) {
      throw const ApiException(message: 'No active team selected.');
    }
    if (!_session.isCurrentUserTeamLeader) {
      throw const ApiException(
        statusCode: 403,
        message: 'Only the team leader can edit task details.',
      );
    }

    final userId = user.id;
    final teamId = team.id;
    final authEpoch = _session.authEpoch;
    final userGen = _userGeneration;
    final teamGen = _teamGeneration;

    final updated = await _session.taskRepository.updateTask(
      teamId: teamId,
      taskId: taskId,
      title: title,
      description: description,
      clearDescription: clearDescription,
      assigneeId: assigneeId,
      priority: priority,
      dueAt: dueAt,
      clearDueAt: clearDueAt,
      estimatedMinutes: estimatedMinutes,
      clearEstimatedMinutes: clearEstimatedMinutes,
      milestoneId: milestoneId,
      clearMilestoneId: clearMilestoneId,
    );
    if (!_isSameTeamContext(
      authEpoch: authEpoch,
      userId: userId,
      teamId: teamId,
      userGen: userGen,
      teamGen: teamGen,
    )) {
      return updated;
    }
    _tasks = _tasks.map((t) => t.id == updated.id ? updated : t).toList();
    final progress = await _session.progressRepository.getTeamProgress(teamId);
    if (!_isSameTeamContext(
      authEpoch: authEpoch,
      userId: userId,
      teamId: teamId,
      userGen: userGen,
      teamGen: teamGen,
    )) {
      return updated;
    }
    _progress = progress;
    final reminders = await _session.notificationRepository.listNotifications();
    if (_isSameUserContext(
      authEpoch: authEpoch,
      userId: userId,
      userGen: userGen,
    )) {
      _reminders = reminders;
    }
    if (!_isDisposed) {
      notifyListeners();
    }
    return updated;
  }

  Future<SubmissionVersion> submitLink({
    required String milestoneId,
    required String url,
    required bool isRevision,
  }) async {
    final team = _session.selectedTeam;
    final user = _session.currentUser;
    if (team == null || user == null || !user.isStudent) {
      throw const ApiException(message: 'No active team selected.');
    }
    final userId = user.id;
    final teamId = team.id;
    final authEpoch = _session.authEpoch;
    final userGen = _userGeneration;
    final teamGen = _teamGeneration;

    final version = await _session.milestoneRepository.submitLink(
      teamId: teamId,
      milestoneId: milestoneId,
      url: url,
      isRevision: isRevision,
    );
    if (!_isSameTeamContext(
      authEpoch: authEpoch,
      userId: userId,
      teamId: teamId,
      userGen: userGen,
      teamGen: teamGen,
    )) {
      return version;
    }
    await refreshMilestone(milestoneId);
    final reminders = await _session.notificationRepository.listNotifications();
    if (_isSameUserContext(
      authEpoch: authEpoch,
      userId: userId,
      userGen: userGen,
    )) {
      _reminders = reminders;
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
    final user = _session.currentUser;
    if (team == null || user == null || !user.isStudent) {
      throw const ApiException(message: 'No active team selected.');
    }
    final userId = user.id;
    final teamId = team.id;
    final authEpoch = _session.authEpoch;
    final userGen = _userGeneration;
    final teamGen = _teamGeneration;

    final version = await _session.milestoneRepository.submitFile(
      teamId: teamId,
      milestoneId: milestoneId,
      filename: filename,
      bytes: bytes,
      isRevision: isRevision,
    );
    if (!_isSameTeamContext(
      authEpoch: authEpoch,
      userId: userId,
      teamId: teamId,
      userGen: userGen,
      teamGen: teamGen,
    )) {
      return version;
    }
    await refreshMilestone(milestoneId);
    final reminders = await _session.notificationRepository.listNotifications();
    if (_isSameUserContext(
      authEpoch: authEpoch,
      userId: userId,
      userGen: userGen,
    )) {
      _reminders = reminders;
      notifyListeners();
    }
    return version;
  }

  Future<Uint8List?> downloadSubmissionFile({
    required String milestoneId,
    required String versionId,
  }) async {
    final team = _session.selectedTeam;
    final user = _session.currentUser;
    if (team == null || user == null) {
      throw const ApiException(message: 'No active team selected.');
    }
    return _session.milestoneRepository.downloadSubmissionFile(
      teamId: team.id,
      milestoneId: milestoneId,
      versionId: versionId,
    );
  }

  Future<void> loadCalendarMonth(DateTime localMonth) async {
    final team = _session.selectedTeam;
    final user = _session.currentUser;
    if (team == null || user == null || !user.isStudent) return;

    final normalized = DateTime(localMonth.year, localMonth.month);
    final userId = user.id;
    final teamId = team.id;
    final authEpoch = _session.authEpoch;
    final userGen = _userGeneration;
    final teamGen = _teamGeneration;
    final calendarGen = ++_calendarGeneration;

    _isCalendarLoading = true;
    _calendarError = null;
    notifyListeners();

    try {
      final startUtc = DateTime(normalized.year, normalized.month).toUtc();
      final endUtc = DateTime(normalized.year, normalized.month + 1).toUtc();
      final items = await _session.progressRepository.getTeamCalendar(
        teamId: teamId,
        startAt: startUtc,
        endAt: endUtc,
      );
      if (!_isSameTeamContext(
            authEpoch: authEpoch,
            userId: userId,
            teamId: teamId,
            userGen: userGen,
            teamGen: teamGen,
          ) ||
          _calendarGeneration != calendarGen) {
        return;
      }
      _loadedCalendarMonth = normalized;
      _monthCalendarItems = items;
    } on ApiException catch (e) {
      if (!_isSameTeamContext(
            authEpoch: authEpoch,
            userId: userId,
            teamId: teamId,
            userGen: userGen,
            teamGen: teamGen,
          ) ||
          _calendarGeneration != calendarGen) {
        return;
      }
      _calendarError = e.message;
    } finally {
      if (_isSameTeamContext(
            authEpoch: authEpoch,
            userId: userId,
            teamId: teamId,
            userGen: userGen,
            teamGen: teamGen,
          ) &&
          _calendarGeneration == calendarGen) {
        _isCalendarLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> markReminderRead(String reminderId) async {
    final user = _session.currentUser;
    if (user == null || !user.isStudent) return;
    final userId = user.id;
    final authEpoch = _session.authEpoch;
    final userGen = _userGeneration;

    final receipt = await _session.notificationRepository.markRead(reminderId);
    if (!_isSameUserContext(
      authEpoch: authEpoch,
      userId: userId,
      userGen: userGen,
    )) {
      return;
    }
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
    final user = _session.currentUser;
    if (user == null || !user.isStudent) return;
    final userId = user.id;
    final authEpoch = _session.authEpoch;
    final userGen = _userGeneration;
    final remindersGen = ++_remindersGeneration;

    final reminders = await _session.notificationRepository.listNotifications();
    if (!_isSameUserContext(
          authEpoch: authEpoch,
          userId: userId,
          userGen: userGen,
        ) ||
        _remindersGeneration != remindersGen) {
      return;
    }
    _reminders = reminders;
    notifyListeners();
  }

  Future<FocusSession> startFocusSession({String? taskId}) async {
    final user = _session.currentUser;
    if (user == null || !user.isStudent) {
      throw const ApiException(message: 'Student session required.');
    }
    final userId = user.id;
    final authEpoch = _session.authEpoch;
    final userGen = _userGeneration;

    final created = await _session.focusRepository.startSession(taskId: taskId);
    if (!_isSameUserContext(
      authEpoch: authEpoch,
      userId: userId,
      userGen: userGen,
    )) {
      return created;
    }
    _focusSessions = [created, ..._focusSessions];
    _selectedFocusSessionId = created.id;
    notifyListeners();
    return created;
  }

  Future<FocusSession> pauseFocusSession(String sessionId) async {
    final user = _session.currentUser;
    if (user == null || !user.isStudent) {
      throw const ApiException(message: 'Student session required.');
    }
    final userId = user.id;
    final authEpoch = _session.authEpoch;
    final userGen = _userGeneration;

    final updated = await _session.focusRepository.pauseSession(sessionId);
    if (_isSameUserContext(
      authEpoch: authEpoch,
      userId: userId,
      userGen: userGen,
    )) {
      _replaceFocusSession(updated);
    }
    return updated;
  }

  Future<FocusSession> resumeFocusSession(String sessionId) async {
    final user = _session.currentUser;
    if (user == null || !user.isStudent) {
      throw const ApiException(message: 'Student session required.');
    }
    final userId = user.id;
    final authEpoch = _session.authEpoch;
    final userGen = _userGeneration;

    final updated = await _session.focusRepository.resumeSession(sessionId);
    if (_isSameUserContext(
      authEpoch: authEpoch,
      userId: userId,
      userGen: userGen,
    )) {
      _replaceFocusSession(updated);
    }
    return updated;
  }

  Future<FocusSession> finishFocusSession(String sessionId) async {
    final user = _session.currentUser;
    if (user == null || !user.isStudent) {
      throw const ApiException(message: 'Student session required.');
    }
    final userId = user.id;
    final authEpoch = _session.authEpoch;
    final userGen = _userGeneration;

    final updated = await _session.focusRepository.finishSession(sessionId);
    if (_isSameUserContext(
      authEpoch: authEpoch,
      userId: userId,
      userGen: userGen,
    )) {
      if (_selectedFocusSessionId == sessionId) {
        _selectedFocusSessionId = null;
      }
      _replaceFocusSession(updated);
    }
    return updated;
  }

  Future<void> refreshFocusSessions() async {
    final user = _session.currentUser;
    if (user == null || !user.isStudent) return;
    final userId = user.id;
    final authEpoch = _session.authEpoch;
    final userGen = _userGeneration;
    final focusGen = ++_focusGeneration;

    final sessions = await _session.focusRepository.listSessions();
    if (!_isSameUserContext(
          authEpoch: authEpoch,
          userId: userId,
          userGen: userGen,
        ) ||
        _focusGeneration != focusGen) {
      return;
    }
    _focusSessions = sessions;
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

  String? milestoneName(String? milestoneId) {
    if (milestoneId == null) return null;
    for (final m in _milestones) {
      if (m.id == milestoneId) return m.name;
    }
    return null;
  }

  @override
  void dispose() {
    _isDisposed = true;
    _session.removeListener(_handleSessionChanged);
    _undoTimer?.cancel();
    super.dispose();
  }
}
