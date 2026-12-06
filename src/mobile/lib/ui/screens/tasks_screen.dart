import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/motion/gt_motion.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/task_models.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../widgets/gt_animations.dart';
import '../widgets/gt_progress_ring.dart';
import '../widgets/gt_states.dart';
import 'task_detail_sheet.dart';

enum TasksTabMode { board, myTasks, allTeam }

/// Tasks workspace (`ms_tasks.dc.html`, `ms_mytasks.dc.html`, `ms_alltasks.dc.html`):
/// Board (`To do`, `In progress`, `Done`), My tasks, and All team views,
/// with search/filters, leader task creation, permitted status updates, and
/// a 4-second Undo toast after completion.
class TasksScreen extends StatefulWidget {
  const TasksScreen({
    super.key,
    required this.session,
    required this.workspace,
    this.initialMode = TasksTabMode.myTasks,
  });

  final SessionController session;
  final WorkspaceController workspace;
  final TasksTabMode initialMode;

  @override
  State<TasksScreen> createState() => TasksScreenState();
}

class TasksScreenState extends State<TasksScreen> {
  late TasksTabMode _mode;
  final _searchController = TextEditingController();
  bool _showSearch = false;
  String _searchQuery = '';
  TaskStatus? _boardStatusFilter;
  TaskStatus? _allStatusFilter;
  TaskPriority? _allPriorityFilter;
  String? _allAssigneeFilter;
  String? _allMilestoneFilter;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _hasAllTeamFilters =>
      _allStatusFilter != null ||
      _allPriorityFilter != null ||
      _allAssigneeFilter != null ||
      _allMilestoneFilter != null ||
      _searchQuery.isNotEmpty;

  void _clearAllFilters() {
    setState(() {
      _searchQuery = '';
      _searchController.clear();
      _boardStatusFilter = null;
      _allStatusFilter = null;
      _allPriorityFilter = null;
      _allAssigneeFilter = null;
      _allMilestoneFilter = null;
    });
  }

  List<TaskItem> _applySearch(List<TaskItem> source) {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return source;
    return source.where((t) {
      if (t.title.toLowerCase().contains(q)) return true;
      if ((t.description ?? '').toLowerCase().contains(q)) return true;
      final assignee = widget.workspace.memberName(t.assigneeId).toLowerCase();
      if (assignee.contains(q)) return true;
      final milestone = (widget.workspace.milestoneName(t.milestoneId) ?? '')
          .toLowerCase();
      return milestone.contains(q);
    }).toList();
  }

  List<TaskItem> _sortByDue(List<TaskItem> source) {
    final sorted = List<TaskItem>.from(source);
    sorted.sort((a, b) {
      if (a.dueAt != null && b.dueAt != null) {
        final cmp = a.dueAt!.compareTo(b.dueAt!);
        if (cmp != 0) return cmp;
      } else if (a.dueAt != null) {
        return -1;
      } else if (b.dueAt != null) {
        return 1;
      }
      return a.createdAt.compareTo(b.createdAt);
    });
    return sorted;
  }

  Future<void> openCreateTaskSheet() async {
    final team = widget.session.selectedTeam;
    if (team == null ||
        team.members.isEmpty ||
        !widget.session.isCurrentUserTeamLeader) {
      return;
    }

    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: GtColors.surfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) =>
          TaskFormSheet(session: widget.session, workspace: widget.workspace),
    );
  }

  Future<void> _toggleTask(TaskItem task) async {
    final next = task.isDone ? TaskStatus.todo : TaskStatus.done;
    await _setTaskStatus(task, next);
  }

  Future<void> _setTaskStatus(TaskItem task, TaskStatus next) async {
    try {
      await widget.workspace.setTaskStatus(task, next);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  void _openDetail(TaskItem task) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TaskDetailSheet(
        session: widget.session,
        workspace: widget.workspace,
        taskId: task.id,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.session, widget.workspace]),
      builder: (context, _) {
        final team = widget.session.selectedTeam;
        if (team == null) {
          return const GtEmptyState(
            title: 'No active team',
            message: 'Create or join a team to manage tasks.',
          );
        }

        if (widget.workspace.isLoading && widget.workspace.tasks.isEmpty) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
            children: const [
              GtSkeletonCard(lines: 2),
              SizedBox(height: 12),
              GtSkeletonCard(lines: 3),
              SizedBox(height: 12),
              GtSkeletonCard(lines: 3),
            ],
          );
        }

        if (widget.workspace.errorMessage != null &&
            widget.workspace.tasks.isEmpty) {
          return GtErrorState(
            title: 'Could not load tasks',
            message: widget.workspace.errorMessage!,
            onRetry: widget.workspace.refreshAll,
          );
        }

        final myTasks = _applySearch(widget.workspace.myTasks);
        final allTasks = _applySearch(widget.workspace.tasks);
        final myDone = widget.workspace.myTasks.where((t) => t.isDone).length;
        final myTotal = widget.workspace.myTasks.length;
        final teamDone = widget.workspace.tasks.where((t) => t.isDone).length;
        final teamTotal = widget.workspace.tasks.length;
        final undo = widget.workspace.undoEntry;

        return Stack(
          children: [
            RefreshIndicator(
              color: GtColors.burgundy,
              onRefresh: widget.workspace.refreshAll,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 96),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('Tasks', style: GtTheme.display(size: 24)),
                      ),
                      IconButton(
                        key: const Key('tasks_search_toggle'),
                        tooltip: _showSearch ? 'Hide search' : 'Search tasks',
                        onPressed: () {
                          setState(() {
                            _showSearch = !_showSearch;
                            if (!_showSearch && _searchQuery.isNotEmpty) {
                              _searchQuery = '';
                              _searchController.clear();
                            }
                          });
                        },
                        icon: Icon(
                          _showSearch
                              ? Icons.search_off_rounded
                              : Icons.search_rounded,
                        ),
                      ),
                      if (widget.session.isCurrentUserTeamLeader) ...[
                        const SizedBox(width: 4),
                        FilledButton.icon(
                          key: const Key('tasks_create_button'),
                          onPressed: openCreateTaskSheet,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(44, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('New task'),
                        ),
                      ],
                    ],
                  ),
                  if (_showSearch) ...[
                    const SizedBox(height: 10),
                    TextField(
                      key: const Key('tasks_search_field'),
                      controller: _searchController,
                      onChanged: (value) =>
                          setState(() => _searchQuery = value),
                      decoration: InputDecoration(
                        hintText: 'Search tasks, members, or milestones…',
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        suffixIcon: _searchQuery.isEmpty
                            ? null
                            : IconButton(
                                key: const Key('tasks_search_clear'),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                                icon: const Icon(Icons.close_rounded, size: 18),
                              ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  _buildSegmentedTabs(),
                  const SizedBox(height: 14),
                  _buildProgressCard(
                    teamName: team.name,
                    myDone: myDone,
                    myTotal: myTotal,
                    teamDone: teamDone,
                    teamTotal: teamTotal,
                  ),
                  const SizedBox(height: 16),
                  if (_mode == TasksTabMode.board)
                    _buildBoardView(allTasks)
                  else if (_mode == TasksTabMode.myTasks)
                    _buildMyTasksView(myTasks)
                  else
                    _buildAllTeamView(allTasks),
                ],
              ),
            ),
            if (undo != null)
              Positioned(
                left: 16,
                right: 16,
                bottom: 14,
                child: SafeArea(
                  top: false,
                  child: GtRiseIn(
                    key: ValueKey<int>(widget.workspace.toastSequence),
                    offsetY: 20,
                    child: GtToastBanner(
                      title: myDone == myTotal && myTotal > 0
                          ? 'All clear — nice work!'
                          : 'Task done — one step closer.',
                      subtitle:
                          'Team progress now ${undo.teamDoneCount} of ${undo.teamTotalCount}',
                      actionLabel: 'Undo',
                      onAction: widget.workspace.undoLastCompletion,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildSegmentedTabs() {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: GtColors.softDivider,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          _SegmentTab(
            label: 'Board',
            selected: _mode == TasksTabMode.board,
            onTap: () => setState(() => _mode = TasksTabMode.board),
          ),
          _SegmentTab(
            label: 'My tasks',
            selected: _mode == TasksTabMode.myTasks,
            onTap: () => setState(() => _mode = TasksTabMode.myTasks),
          ),
          _SegmentTab(
            label: 'All team',
            selected: _mode == TasksTabMode.allTeam,
            onTap: () => setState(() => _mode = TasksTabMode.allTeam),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressCard({
    required String teamName,
    required int myDone,
    required int myTotal,
    required int teamDone,
    required int teamTotal,
  }) {
    final myRatio = myTotal == 0 ? 0.0 : myDone / myTotal;
    final teamRatio = teamTotal == 0 ? 0.0 : teamDone / teamTotal;
    final openMy = myTotal - myDone;
    final headline = myTotal == 0
        ? 'No tasks assigned to you'
        : openMy == 0
        ? 'All clear for now'
        : openMy == 1
        ? 'One to go'
        : '$openMy tasks need you';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: GtColors.surfaceWhite,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: GtColors.cardBorder),
      ),
      child: Row(
        children: [
          GtProgressRing(
            progress: myRatio,
            centerLabel: '$myDone/$myTotal',
            size: 64,
            strokeWidth: 7,
            progressColor: GtColors.burgundy,
            trackColor: GtColors.softDivider,
            labelColor: GtColors.ink,
            labelFontSize: 15,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(headline, style: GtTheme.display(size: 17)),
                const SizedBox(height: 2),
                Text(
                  '$teamName · $teamDone of $teamTotal tasks done',
                  style: GtTheme.body(size: 13, color: GtColors.mutedInk),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    height: 6,
                    color: GtColors.softDivider,
                    alignment: Alignment.centerLeft,
                    child: AnimatedFractionallySizedBox(
                      duration: GtMotion.durationOrZero(
                        context,
                        const Duration(milliseconds: 700),
                      ),
                      curve: GtMotion.draw,
                      widthFactor: teamRatio,
                      child: Container(height: 6, color: GtColors.burgundy),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMyTasksView(List<TaskItem> myTasks) {
    if (widget.workspace.myTasks.isEmpty) {
      return const GtEmptyState(
        icon: Icons.check_circle_outline_rounded,
        title: 'No tasks assigned to you',
        message: 'Tasks assigned to you by your Team Lead appear here.',
      );
    }

    if (myTasks.isEmpty) {
      return GtEmptyState(
        icon: Icons.search_off_rounded,
        title: 'No matching tasks',
        message: 'Try another keyword or clear your search.',
        actionLabel: 'Clear search',
        onAction: _clearAllFilters,
      );
    }

    final nowUtc = DateTime.now().toUtc();
    final soonCutoff = nowUtc.add(const Duration(hours: 48));
    final openTasks = _sortByDue(myTasks.where((t) => !t.isDone).toList());
    final urgentOpen = openTasks
        .where(
          (t) =>
              t.isOverdueAt(nowUtc) ||
              (t.dueAt != null && !t.dueAt!.isAfter(soonCutoff)),
        )
        .toList();
    final laterOpen = openTasks
        .where((t) => !urgentOpen.any((u) => u.id == t.id))
        .toList();
    final doneTasks = _sortByDue(myTasks.where((t) => t.isDone).toList());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (urgentOpen.isNotEmpty) ...[
          Text(
            'OVERDUE & DUE SOON (${urgentOpen.length})',
            style: GtTheme.body(
              size: 12,
              weight: FontWeight.w700,
              color: GtColors.supportingRed,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 10),
          ...urgentOpen.map(
            (t) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _TaskCardRow(
                task: t,
                milestoneName: widget.workspace.milestoneName(t.milestoneId),
                canToggle: widget.workspace.canToggleTask(t),
                isBusy: widget.workspace.isTaskBusy(t.id),
                onToggle: () => _toggleTask(t),
                onStatusSelected: (next) => _setTaskStatus(t, next),
                onTap: () => _openDetail(t),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        Text(
          'ACTIVE (${laterOpen.length})',
          style: GtTheme.body(
            size: 12,
            weight: FontWeight.w700,
            color: GtColors.mutedInk,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 10),
        if (openTasks.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: GtColors.surfaceWhite,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: GtColors.cardBorder),
            ),
            child: Text(
              'You have completed all of your assigned tasks.',
              style: GtTheme.body(size: 14, color: GtColors.mutedInk),
            ),
          )
        else if (laterOpen.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: GtColors.surfaceWhite,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: GtColors.cardBorder),
            ),
            child: Text(
              'No other active tasks right now.',
              style: GtTheme.body(size: 13, color: GtColors.mutedInk),
            ),
          )
        else
          ...laterOpen.map(
            (t) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _TaskCardRow(
                task: t,
                milestoneName: widget.workspace.milestoneName(t.milestoneId),
                canToggle: widget.workspace.canToggleTask(t),
                isBusy: widget.workspace.isTaskBusy(t.id),
                onToggle: () => _toggleTask(t),
                onStatusSelected: (next) => _setTaskStatus(t, next),
                onTap: () => _openDetail(t),
              ),
            ),
          ),
        if (doneTasks.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'RECENTLY DONE (${doneTasks.length})',
            style: GtTheme.body(
              size: 12,
              weight: FontWeight.w700,
              color: GtColors.mutedInk,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 10),
          ...doneTasks.map(
            (t) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _TaskCardRow(
                task: t,
                milestoneName: widget.workspace.milestoneName(t.milestoneId),
                canToggle: widget.workspace.canToggleTask(t),
                isBusy: widget.workspace.isTaskBusy(t.id),
                onToggle: () => _toggleTask(t),
                onStatusSelected: (next) => _setTaskStatus(t, next),
                onTap: () => _openDetail(t),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBoardView(List<TaskItem> allTasks) {
    if (widget.workspace.tasks.isEmpty) {
      return const GtEmptyState(
        icon: Icons.view_kanban_outlined,
        title: 'Board is empty',
        message: 'Team tasks created by your Team Lead will appear across To do, In progress, and Done.',
      );
    }

    if (allTasks.isEmpty) {
      return GtEmptyState(
        icon: Icons.search_off_rounded,
        title: 'No matching tasks',
        message: 'Clear search to view all board columns.',
        actionLabel: 'Clear search',
        onAction: _clearAllFilters,
      );
    }

    final visibleStatuses = _boardStatusFilter == null
        ? TaskStatus.values
        : <TaskStatus>[_boardStatusFilter!];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text('All (${allTasks.length})'),
                  selected: _boardStatusFilter == null,
                  onSelected: (_) => setState(() => _boardStatusFilter = null),
                ),
              ),
              ...TaskStatus.values.map((status) {
                final count = allTasks.where((t) => t.status == status).length;
                final selected = _boardStatusFilter == status;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text('${status.label} ($count)'),
                    selected: selected,
                    onSelected: (_) => setState(
                      () => _boardStatusFilter = selected ? null : status,
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 14),
        ...visibleStatuses.map((status) {
          final items = _sortByDue(
            allTasks.where((t) => t.status == status).toList(),
          );
          return Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      status.label.toUpperCase(),
                      style: GtTheme.body(
                        size: 12,
                        weight: FontWeight.w700,
                        color: GtColors.mutedInk,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(width: 8),
                    GtStatusChip(
                      label: '${items.length}',
                      foreground: GtColors.burgundy,
                      background: GtColors.softBlush,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (items.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: GtColors.surfaceWhite,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: GtColors.cardBorder),
                    ),
                    child: Text(
                      'No tasks in ${status.label}.',
                      style: GtTheme.body(size: 13, color: GtColors.mutedInk),
                    ),
                  )
                else
                  ...items.map(
                    (t) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _TaskCardRow(
                        task: t,
                        assigneeName: widget.workspace.memberName(t.assigneeId),
                        milestoneName: widget.workspace.milestoneName(
                          t.milestoneId,
                        ),
                        canToggle: widget.workspace.canToggleTask(t),
                        isBusy: widget.workspace.isTaskBusy(t.id),
                        onToggle: () => _toggleTask(t),
                        onStatusSelected: (next) => _setTaskStatus(t, next),
                        onTap: () => _openDetail(t),
                      ),
                    ),
                  ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildAllTeamView(List<TaskItem> allTasks) {
    if (widget.workspace.tasks.isEmpty) {
      return const GtEmptyState(
        icon: Icons.group_outlined,
        title: 'No team tasks yet',
        message: 'Team tasks assigned across members appear here.',
      );
    }

    final teamMembers = widget.session.selectedTeam?.members ?? const [];
    final milestones = widget.workspace.milestones;
    final filtered = _sortByDue(
      allTasks.where((t) {
        if (_allStatusFilter != null && t.status != _allStatusFilter) {
          return false;
        }
        if (_allPriorityFilter != null && t.priority != _allPriorityFilter) {
          return false;
        }
        if (_allAssigneeFilter != null && t.assigneeId != _allAssigneeFilter) {
          return false;
        }
        if (_allMilestoneFilter != null &&
            t.milestoneId != _allMilestoneFilter) {
          return false;
        }
        return true;
      }).toList(),
    );

    final nowUtc = DateTime.now().toUtc();
    final overdueCount = filtered.where((t) => t.isOverdueAt(nowUtc)).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            PopupMenuButton<TaskStatus?>(
              key: const Key('tasks_filter_status'),
              onSelected: (value) => setState(() => _allStatusFilter = value),
              itemBuilder: (_) => [
                const PopupMenuItem<TaskStatus?>(
                  value: null,
                  child: Text('All statuses'),
                ),
                ...TaskStatus.values.map(
                  (s) => PopupMenuItem<TaskStatus?>(
                    value: s,
                    child: Text(s.label),
                  ),
                ),
              ],
              child: Chip(
                label: Text(_allStatusFilter?.label ?? 'Status'),
                avatar: const Icon(Icons.expand_more_rounded, size: 16),
              ),
            ),
            PopupMenuButton<TaskPriority?>(
              key: const Key('tasks_filter_priority'),
              onSelected: (value) => setState(() => _allPriorityFilter = value),
              itemBuilder: (_) => [
                const PopupMenuItem<TaskPriority?>(
                  value: null,
                  child: Text('All priorities'),
                ),
                ...TaskPriority.values.map(
                  (p) => PopupMenuItem<TaskPriority?>(
                    value: p,
                    child: Text(p.label),
                  ),
                ),
              ],
              child: Chip(
                label: Text(_allPriorityFilter?.label ?? 'Priority'),
                avatar: const Icon(Icons.expand_more_rounded, size: 16),
              ),
            ),
            if (teamMembers.isNotEmpty)
              PopupMenuButton<String?>(
                key: const Key('tasks_filter_assignee'),
                onSelected: (value) =>
                    setState(() => _allAssigneeFilter = value),
                itemBuilder: (_) => [
                  const PopupMenuItem<String?>(
                    value: null,
                    child: Text('All assignees'),
                  ),
                  ...teamMembers.map(
                    (m) => PopupMenuItem<String?>(
                      value: m.userId,
                      child: Text(m.displayName),
                    ),
                  ),
                ],
                child: Chip(
                  label: Text(
                    _allAssigneeFilter == null
                        ? 'Assignee'
                        : widget.workspace.memberName(_allAssigneeFilter!),
                  ),
                  avatar: const Icon(Icons.expand_more_rounded, size: 16),
                ),
              ),
            if (milestones.isNotEmpty)
              PopupMenuButton<String?>(
                key: const Key('tasks_filter_milestone'),
                onSelected: (value) =>
                    setState(() => _allMilestoneFilter = value),
                itemBuilder: (_) => [
                  const PopupMenuItem<String?>(
                    value: null,
                    child: Text('All milestones'),
                  ),
                  ...milestones.map(
                    (m) => PopupMenuItem<String?>(
                      value: m.id,
                      child: Text(m.name),
                    ),
                  ),
                ],
                child: Chip(
                  label: Text(
                    _allMilestoneFilter == null
                        ? 'Milestone'
                        : (widget.workspace.milestoneName(
                                _allMilestoneFilter,
                              ) ??
                              'Milestone'),
                  ),
                  avatar: const Icon(Icons.expand_more_rounded, size: 16),
                ),
              ),
            if (_hasAllTeamFilters)
              ActionChip(
                key: const Key('tasks_filter_clear'),
                label: const Text('Clear'),
                onPressed: _clearAllFilters,
              ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${filtered.length} tasks · sorted by due date',
              style: GtTheme.body(size: 12, color: GtColors.mutedInk),
            ),
            if (overdueCount > 0)
              Text(
                '$overdueCount overdue',
                style: GtTheme.body(
                  size: 12,
                  weight: FontWeight.w700,
                  color: GtColors.supportingRed,
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (filtered.isEmpty)
          GtEmptyState(
            icon: Icons.filter_alt_off_outlined,
            title: 'No tasks match these filters',
            message: 'Try widening or clearing one of your filters.',
            actionLabel: 'Reset filters',
            onAction: _clearAllFilters,
          )
        else
          ...filtered.map(
            (t) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _TaskCardRow(
                task: t,
                assigneeName: widget.workspace.memberName(t.assigneeId),
                milestoneName: widget.workspace.milestoneName(t.milestoneId),
                canToggle: widget.workspace.canToggleTask(t),
                isBusy: widget.workspace.isTaskBusy(t.id),
                onToggle: () => _toggleTask(t),
                onStatusSelected: (next) => _setTaskStatus(t, next),
                onTap: () => _openDetail(t),
              ),
            ),
          ),
      ],
    );
  }
}

class _SegmentTab extends StatelessWidget {
  const _SegmentTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 40,
          decoration: BoxDecoration(
            color: selected ? GtColors.surfaceWhite : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: GtColors.ink.withValues(alpha: 0.08),
                      blurRadius: 3,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: GtTheme.body(
              size: 14,
              weight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? GtColors.burgundy : GtColors.mutedInk,
            ),
          ),
        ),
      ),
    );
  }
}

class _TaskCardRow extends StatelessWidget {
  const _TaskCardRow({
    required this.task,
    required this.canToggle,
    required this.isBusy,
    required this.onToggle,
    required this.onTap,
    this.assigneeName,
    this.milestoneName,
    this.onStatusSelected,
  });

  final TaskItem task;
  final bool canToggle;
  final bool isBusy;
  final VoidCallback onToggle;
  final VoidCallback onTap;
  final String? assigneeName;
  final String? milestoneName;
  final ValueChanged<TaskStatus>? onStatusSelected;

  @override
  Widget build(BuildContext context) {
    final isDone = task.isDone;
    final isOverdue = task.isOverdueAt(DateTime.now().toUtc());
    final dueText = task.dueAt != null
        ? DateFormat('d MMM').format(task.dueAt!.toLocal())
        : null;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: AnimatedContainer(
        duration: GtMotion.durationOrZero(
          context,
          const Duration(milliseconds: 260),
        ),
        padding: const EdgeInsets.fromLTRB(8, 12, 14, 12),
        decoration: BoxDecoration(
          color: isDone ? GtColors.completedRowBg : GtColors.surfaceWhite,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isDone ? GtColors.softDivider : GtColors.cardBorder,
          ),
        ),
        child: Row(
          children: [
            GtSparkCheckbox(
              checked: isDone,
              enabled: canToggle,
              isBusy: isBusy,
              semanticLabel:
                  '${isDone ? 'Mark not done' : 'Mark done'}: ${task.title}',
              onTap: onToggle,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (milestoneName != null) ...[
                    Row(
                      children: [
                        const Icon(
                          Icons.flag_outlined,
                          size: 13,
                          color: GtColors.mutedInk,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            milestoneName!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GtTheme.body(
                              size: 12,
                              color: GtColors.mutedInk,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                  ],
                  Text(
                    task.title,
                    style:
                        GtTheme.body(
                          size: 15,
                          weight: FontWeight.w600,
                          color: isDone ? GtColors.mutedInk : GtColors.ink,
                        ).copyWith(
                          decoration: isDone
                              ? TextDecoration.lineThrough
                              : null,
                          decorationColor: GtColors.mutedInk,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      GtStatusChip(
                        label: task.status.label,
                        foreground: isDone
                            ? GtColors.statusNavyDeep
                            : task.status == TaskStatus.inProgress
                            ? GtColors.statusCobalt
                            : GtColors.mutedInk,
                        background:
                            isDone || task.status == TaskStatus.inProgress
                            ? GtColors.statusBlueBg
                            : GtColors.softDivider,
                        icon: isDone
                            ? Icons.check_circle_outline_rounded
                            : task.status == TaskStatus.inProgress
                            ? Icons.timelapse_rounded
                            : Icons.radio_button_unchecked_rounded,
                      ),
                      GtPriorityBars.fromTaskPriority(task.priority),
                      if (isOverdue) const GtLateBadge(label: 'OVERDUE'),
                      if (assigneeName != null) ...[
                        GtInitialsAvatar(
                          displayName: assigneeName!,
                          size: 20,
                          background: GtColors.softBlush,
                          foreground: GtColors.burgundy,
                          fontSize: 9,
                        ),
                        Text(
                          assigneeName!,
                          style: GtTheme.body(
                            size: 12,
                            color: GtColors.mutedInk,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            if (dueText != null) ...[
              const SizedBox(width: 8),
              Text(
                dueText,
                style: GtTheme.body(
                  size: 12,
                  weight: FontWeight.w700,
                  color:
                      !isDone &&
                          (isOverdue || task.priority == TaskPriority.high)
                      ? GtColors.supportingRed
                      : GtColors.mutedInk,
                ),
              ),
            ],
            if (onStatusSelected != null && canToggle)
              PopupMenuButton<TaskStatus>(
                tooltip: 'Move status',
                enabled: !isBusy,
                icon: const Icon(
                  Icons.more_vert_rounded,
                  size: 18,
                  color: GtColors.mutedInk,
                ),
                onSelected: onStatusSelected,
                itemBuilder: (_) => TaskStatus.values
                    .map(
                      (s) => PopupMenuItem<TaskStatus>(
                        value: s,
                        child: Text(s.label),
                      ),
                    )
                    .toList(),
              ),
          ],
        ),
      ),
    );
  }
}
