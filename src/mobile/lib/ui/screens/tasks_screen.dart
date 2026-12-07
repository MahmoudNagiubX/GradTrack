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
import '../widgets/gt_illustrations.dart';
import '../widgets/gt_progress_ring.dart';
import '../widgets/gt_states.dart';
import 'task_detail_sheet.dart';

enum TasksTabMode { board, myTasks, allTeam }

/// Tasks workspace (`m_tasks.dc.html`):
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
              GtSkeletonBox(width: 120, height: 22, borderRadius: 8),
              SizedBox(height: 14),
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
        final showProgress = _mode != TasksTabMode.myTasks || myTotal > 0;
        final isEmptyTaskView = _mode == TasksTabMode.myTasks
            ? myTasks.isEmpty
            : allTasks.isEmpty;

        final taskHeaderChildren = <Widget>[
          Stack(
            key: const Key('tasks_page_header'),
            clipBehavior: Clip.none,
            children: [
              const Positioned(
                top: -14,
                left: -18,
                right: -18,
                child: GtScreenTrackBackdrop(
                  variant: GtBackdropVariant.tasks,
                  height: 82,
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  GtRiseIn(
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Tasks',
                            style: GtTheme.display(size: 24),
                          ),
                        ),
                        _TasksHeaderIconButton(
                          key: const Key('tasks_search_toggle'),
                          tooltip: _showSearch ? 'Hide search' : 'Search tasks',
                          active: _showSearch,
                          icon: _showSearch
                              ? Icons.search_off_rounded
                              : Icons.search_rounded,
                          onPressed: () {
                            setState(() {
                              _showSearch = !_showSearch;
                              if (!_showSearch && _searchQuery.isNotEmpty) {
                                _searchQuery = '';
                                _searchController.clear();
                              }
                            });
                          },
                        ),
                        if (widget.session.isCurrentUserTeamLeader) ...[
                          const SizedBox(width: 8),
                          FilledButton.icon(
                            key: const Key('tasks_create_button'),
                            onPressed: openCreateTaskSheet,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(44, 44),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text('New task'),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (_showSearch)
                    GtRiseIn(
                      offsetY: 6,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: TextField(
                          key: const Key('tasks_search_field'),
                          controller: _searchController,
                          onChanged: (value) =>
                              setState(() => _searchQuery = value),
                          decoration: InputDecoration(
                            hintText: 'Search tasks, members, or milestones…',
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              size: 20,
                            ),
                            suffixIcon: _searchQuery.isEmpty
                                ? null
                                : IconButton(
                                    key: const Key('tasks_search_clear'),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 10),
                ],
              ),
            ],
          ),
          _buildSegmentedTabs(),
          const SizedBox(height: 10),
          if (showProgress) ...[
            GtRiseIn(
              delay: const Duration(milliseconds: 45),
              child: _buildProgressCard(
                teamName: team.name,
                myDone: myDone,
                myTotal: myTotal,
                teamDone: teamDone,
                teamTotal: teamTotal,
                showTeamProgress: _mode != TasksTabMode.myTasks,
              ),
            ),
            const SizedBox(height: 12),
          ],
        ];
        Widget buildTaskListContent({double? emptyCardMinHeight}) {
          final content = switch (_mode) {
            TasksTabMode.board => _buildBoardView(
              allTasks,
              emptyCardMinHeight: emptyCardMinHeight,
            ),
            TasksTabMode.myTasks => _buildMyTasksView(
              myTasks,
              emptyCardMinHeight: emptyCardMinHeight,
            ),
            TasksTabMode.allTeam => _buildAllTeamView(
              allTasks,
              emptyCardMinHeight: emptyCardMinHeight,
            ),
          };

          return AnimatedSwitcher(
            duration: GtMotion.durationOrZero(
              context,
              GtMotion.standardDuration,
            ),
            switchInCurve: GtMotion.standard,
            switchOutCurve: GtMotion.standard,
            child: KeyedSubtree(key: ValueKey(_mode), child: content),
          );
        }

        final taskListContent = buildTaskListContent();
        final hasVisibleTasksInWorkspace = _mode == TasksTabMode.myTasks
            ? widget.workspace.myTasks.isNotEmpty
            : widget.workspace.tasks.isNotEmpty;

        return Stack(
          children: [
            const Positioned.fill(
              child: GtCanvasBackdrop(variant: GtCanvasVariant.tasks),
            ),
            RefreshIndicator(
              color: GtColors.burgundy,
              onRefresh: widget.workspace.refreshAll,
              child: isEmptyTaskView
                  ? CustomScrollView(
                      key: const Key('tasks_empty_viewport'),
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                          sliver: SliverList(
                            delegate: SliverChildListDelegate(
                              taskHeaderChildren,
                            ),
                          ),
                        ),
                        SliverLayoutBuilder(
                          builder: (context, constraints) {
                            final availableCardHeight =
                                constraints.viewportMainAxisExtent -
                                constraints.precedingScrollExtent -
                                24;
                            final emptyCardMinHeight =
                                hasVisibleTasksInWorkspace
                                ? null
                                : availableCardHeight > 280
                                ? availableCardHeight
                                : 280.0;
                            return SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  18,
                                  0,
                                  18,
                                  24,
                                ),
                                child: Center(
                                  child: buildTaskListContent(
                                    emptyCardMinHeight: emptyCardMinHeight,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 96),
                      children: [
                        ...taskHeaderChildren,
                        taskListContent,
                        if (_mode == TasksTabMode.myTasks &&
                            myTasks.length == 1)
                          Padding(
                            key: const Key('tasks_sparse_art'),
                            padding: const EdgeInsets.only(top: 20, bottom: 12),
                            child: Center(
                              child: IgnorePointer(
                                child: ExcludeSemantics(
                                  child: GtRiseIn(
                                    delay: const Duration(milliseconds: 90),
                                    child: const GtEmptyIllustration(
                                      kind: GtEmptyArtKind.tasks,
                                      size: 142,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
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
      key: const Key('tasks_empty_tabs'),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: GtColors.softDivider,
        borderRadius: BorderRadius.circular(13),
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
    required bool showTeamProgress,
  }) {
    final myRatio = myTotal == 0 ? 0.0 : myDone / myTotal;
    final teamRatio = teamTotal == 0 ? 0.0 : teamDone / teamTotal;
    final progressDone = showTeamProgress ? teamDone : myDone;
    final progressTotal = showTeamProgress ? teamTotal : myTotal;
    final progressRatio = showTeamProgress ? teamRatio : myRatio;
    final openMy = myTotal - myDone;
    final headline = showTeamProgress
        ? 'Team progress'
        : myTotal == 0
        ? 'No assigned tasks'
        : openMy == 0
        ? 'All clear for now'
        : openMy == 1
        ? 'One to go'
        : '$openMy tasks need you';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: GtColors.surfaceWhite,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: GtColors.cardBorder),
      ),
      child: Row(
        children: [
          GtProgressRing(
            progress: progressRatio,
            centerLabel: '$progressDone/$progressTotal',
            size: 46,
            strokeWidth: 5.5,
            progressColor: GtColors.burgundy,
            trackColor: GtColors.softDivider,
            labelColor: GtColors.ink,
            labelFontSize: 13,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  headline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GtTheme.display(size: 15.5),
                ),
                const SizedBox(height: 2),
                Text(
                  showTeamProgress
                      ? '$teamName · $teamDone/$teamTotal done'
                      : teamName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GtTheme.body(
                    size: 12.5,
                    color: GtColors.mutedInk,
                    tabular: true,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMyTasksView(
    List<TaskItem> myTasks, {
    double? emptyCardMinHeight,
  }) {
    if (widget.workspace.myTasks.isEmpty) {
      return _TasksCompactEmptyCard(
        useIllustration: true,
        minHeight: emptyCardMinHeight,
        title: 'No assigned tasks',
        message: 'Ask your team leader to assign one.',
      );
    }

    if (myTasks.isEmpty) {
      return _TasksCompactEmptyCard(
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
          _TaskSectionHeader(
            label: 'OVERDUE & DUE SOON (${urgentOpen.length})',
            color: GtColors.supportingRed,
          ),
          const SizedBox(height: 10),
          ...List.generate(urgentOpen.length, (i) {
            final t = urgentOpen[i];
            final card = Padding(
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
            );
            return i < 3
                ? GtRiseIn(
                    delay: Duration(milliseconds: 35 * i),
                    offsetY: 10,
                    child: card,
                  )
                : card;
          }),
          const SizedBox(height: 8),
        ],
        if (openTasks.isEmpty) ...[
          _TaskSectionHeader(label: 'ACTIVE (0)', color: GtColors.mutedInk),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: GtColors.surfaceWhite,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: GtColors.cardBorder),
            ),
            child: Text(
              'All assigned tasks are done.',
              style: GtTheme.body(size: 14, color: GtColors.mutedInk),
            ),
          ),
        ] else if (laterOpen.isNotEmpty) ...[
          _TaskSectionHeader(
            label: 'ACTIVE (${laterOpen.length})',
            color: GtColors.mutedInk,
          ),
          const SizedBox(height: 10),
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
        ],
        if (doneTasks.isNotEmpty) ...[
          const SizedBox(height: 12),
          _TaskSectionHeader(
            label: 'RECENTLY DONE (${doneTasks.length})',
            color: GtColors.mutedInk,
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

  Widget _buildBoardView(
    List<TaskItem> allTasks, {
    double? emptyCardMinHeight,
  }) {
    if (widget.workspace.tasks.isEmpty) {
      return _TasksCompactEmptyCard(
        useIllustration: true,
        minHeight: emptyCardMinHeight,
        title: 'Board is empty',
        message: 'Tasks appear across To do, In progress, and Done.',
      );
    }

    if (allTasks.isEmpty) {
      return _TasksCompactEmptyCard(
        icon: Icons.search_off_rounded,
        title: 'No matching tasks',
        message: 'Clear search to view all board columns.',
        actionLabel: 'Clear search',
        onAction: _clearAllFilters,
      );
    }

    final visibleStatuses = _boardStatusFilter == null
        ? TaskStatus.values
              .where((status) => allTasks.any((task) => task.status == status))
              .toList(growable: false)
        : <TaskStatus>[_boardStatusFilter!];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _TasksFilterPill(
                  label: 'All (${allTasks.length})',
                  selected: _boardStatusFilter == null,
                  onTap: () => setState(() => _boardStatusFilter = null),
                ),
              ),
              ...TaskStatus.values.map((status) {
                final count = allTasks.where((t) => t.status == status).length;
                final selected = _boardStatusFilter == status;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: _TasksFilterPill(
                    label: '${status.label} ($count)',
                    selected: selected,
                    onTap: () => setState(
                      () => _boardStatusFilter = selected ? null : status,
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 10),
        ...visibleStatuses.map((status) {
          final items = _sortByDue(
            allTasks.where((t) => t.status == status).toList(),
          );
          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: status == TaskStatus.done
                            ? GtColors.statusNavyDeep
                            : status == TaskStatus.inProgress
                            ? GtColors.statusCobalt
                            : GtColors.burgundy,
                      ),
                    ),
                    const SizedBox(width: 8),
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
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: GtColors.softBlush,
                        borderRadius: BorderRadius.circular(GtTheme.radiusPill),
                      ),
                      child: Text(
                        '${items.length}',
                        style: GtTheme.body(
                          size: 12,
                          weight: FontWeight.w700,
                          color: GtColors.burgundy,
                          tabular: true,
                        ),
                      ),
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
                        showStatusChip: false,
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

  Widget _buildAllTeamView(
    List<TaskItem> allTasks, {
    double? emptyCardMinHeight,
  }) {
    if (widget.workspace.tasks.isEmpty) {
      return _TasksCompactEmptyCard(
        useIllustration: true,
        minHeight: emptyCardMinHeight,
        title: 'No team tasks yet',
        message: 'Team tasks appear here.',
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
        SingleChildScrollView(
          key: const Key('tasks_filter_scroll'),
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: PopupMenuButton<TaskStatus?>(
                  key: const Key('tasks_filter_status'),
                  onSelected: (value) =>
                      setState(() => _allStatusFilter = value),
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
                  child: _TasksDropdownPill(
                    label: _allStatusFilter?.label ?? 'Status',
                    active: _allStatusFilter != null,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: PopupMenuButton<TaskPriority?>(
                  key: const Key('tasks_filter_priority'),
                  onSelected: (value) =>
                      setState(() => _allPriorityFilter = value),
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
                  child: _TasksDropdownPill(
                    label: _allPriorityFilter?.label ?? 'Priority',
                    active: _allPriorityFilter != null,
                  ),
                ),
              ),
              if (teamMembers.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: PopupMenuButton<String?>(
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
                    child: _TasksDropdownPill(
                      label: _allAssigneeFilter == null
                          ? 'Assignee'
                          : widget.workspace.memberName(_allAssigneeFilter!),
                      active: _allAssigneeFilter != null,
                    ),
                  ),
                ),
              if (milestones.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: PopupMenuButton<String?>(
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
                    child: _TasksDropdownPill(
                      label: _allMilestoneFilter == null
                          ? 'Milestone'
                          : (widget.workspace.milestoneName(
                                  _allMilestoneFilter,
                                ) ??
                                'Milestone'),
                      active: _allMilestoneFilter != null,
                    ),
                  ),
                ),
              if (_hasAllTeamFilters)
                _TasksFilterPill(
                  key: const Key('tasks_filter_clear'),
                  label: 'Clear',
                  selected: false,
                  onTap: _clearAllFilters,
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(
              '${filtered.length} ${filtered.length == 1 ? 'task' : 'tasks'}',
              style: GtTheme.body(
                size: 12.5,
                weight: FontWeight.w600,
                color: GtColors.mutedInk,
                tabular: true,
              ),
            ),
            const Spacer(),
            if (overdueCount > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: GtColors.errorBg,
                  borderRadius: BorderRadius.circular(GtTheme.radiusPill),
                ),
                child: Text(
                  '$overdueCount overdue',
                  style: GtTheme.body(
                    size: 12,
                    weight: FontWeight.w700,
                    color: GtColors.supportingRed,
                    tabular: true,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (filtered.isEmpty)
          _TasksCompactEmptyCard(
            icon: Icons.filter_alt_off_outlined,
            title: 'No tasks match these filters',
            message: 'Clear or adjust a filter.',
            actionLabel: 'Reset filters',
            onAction: _clearAllFilters,
          )
        else
          ...filtered.map(
            (t) => Padding(
              padding: const EdgeInsets.only(bottom: 9),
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

class _TasksCompactEmptyCard extends StatelessWidget {
  const _TasksCompactEmptyCard({
    required this.title,
    required this.message,
    this.useIllustration = false,
    this.icon = Icons.inbox_outlined,
    this.minHeight,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String message;
  final bool useIllustration;
  final IconData icon;
  final double? minHeight;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return GtRiseIn(
      offsetY: 10,
      child: Container(
        key: const Key('tasks_empty_card'),
        width: double.infinity,
        padding: EdgeInsets.symmetric(
          horizontal: 18,
          vertical: useIllustration ? 28 : 20,
        ),
        decoration: BoxDecoration(
          color: GtColors.surfaceWhite,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: GtColors.cardBorder),
          boxShadow: [
            BoxShadow(
              color: GtColors.ink.withValues(alpha: 0.05),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        constraints: BoxConstraints(
          minHeight: minHeight ?? (useIllustration ? 280 : 0),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: useIllustration
              ? MainAxisAlignment.center
              : MainAxisAlignment.start,
          children: [
            if (useIllustration)
              const GtEmptyIllustration(kind: GtEmptyArtKind.tasks, size: 148)
            else
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: GtColors.softBlush,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: GtColors.cardBorder.withValues(alpha: 0.7),
                  ),
                ),
                child: Icon(icon, color: GtColors.burgundy, size: 22),
              ),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: GtTheme.display(size: 16.5),
            ),
            const SizedBox(height: 4),
            Text(
              message,
              textAlign: TextAlign.center,
              style: GtTheme.body(size: 13, color: GtColors.mutedInk),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 12),
              FilledButton(
                onPressed: onAction,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(48, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TasksHeaderIconButton extends StatelessWidget {
  const _TasksHeaderIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.active = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? GtColors.softBlush : GtColors.surfaceWhite,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: active ? GtColors.burgundy : GtColors.cardBorder,
            ),
          ),
          child: Tooltip(
            message: tooltip,
            child: Icon(
              icon,
              size: 20,
              color: active ? GtColors.burgundy : GtColors.ink,
            ),
          ),
        ),
      ),
    );
  }
}

class _TaskSectionHeader extends StatelessWidget {
  const _TaskSectionHeader({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: GtTheme.body(
        size: 12,
        weight: FontWeight.w700,
        color: color,
        letterSpacing: 1.1,
      ),
    );
  }
}

class _TasksFilterPill extends StatelessWidget {
  const _TasksFilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(GtTheme.radiusPill),
        child: AnimatedContainer(
          duration: GtMotion.durationOrZero(context, GtMotion.microDuration),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6.5),
          decoration: BoxDecoration(
            color: selected ? GtColors.softBlush : GtColors.surfaceWhite,
            borderRadius: BorderRadius.circular(GtTheme.radiusPill),
            border: Border.all(
              color: selected ? GtColors.burgundy : GtColors.cardBorder,
              width: selected ? 1.4 : 1.0,
            ),
          ),
          child: Text(
            label,
            style: GtTheme.body(
              size: 12.5,
              weight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? GtColors.burgundy : GtColors.mutedInk,
            ),
          ),
        ),
      ),
    );
  }
}

class _TasksDropdownPill extends StatelessWidget {
  const _TasksDropdownPill({required this.label, required this.active});

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6.5),
      decoration: BoxDecoration(
        color: active ? GtColors.softBlush : GtColors.surfaceWhite,
        borderRadius: BorderRadius.circular(GtTheme.radiusPill),
        border: Border.all(
          color: active ? GtColors.burgundy : GtColors.cardBorder,
          width: active ? 1.4 : 1.0,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 118),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GtTheme.body(
                size: 12.5,
                weight: active ? FontWeight.w700 : FontWeight.w600,
                color: active ? GtColors.burgundy : GtColors.ink,
              ),
            ),
          ),
          const SizedBox(width: 3),
          Icon(
            Icons.expand_more_rounded,
            size: 15,
            color: active ? GtColors.burgundy : GtColors.mutedInk,
          ),
        ],
      ),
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
      child: Semantics(
        button: true,
        selected: selected,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: GtMotion.durationOrZero(context, GtMotion.microDuration),
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 6),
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
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GtTheme.body(
                size: 13.5,
                weight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected ? GtColors.burgundy : GtColors.mutedInk,
              ),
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
    this.showStatusChip = true,
    this.assigneeName,
    this.milestoneName,
    this.onStatusSelected,
  });

  final TaskItem task;
  final bool canToggle;
  final bool isBusy;
  final VoidCallback onToggle;
  final VoidCallback onTap;
  final bool showStatusChip;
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

    final accentColor = isDone
        ? GtColors.softDivider
        : isOverdue || task.priority == TaskPriority.high
        ? GtColors.supportingRed
        : task.status == TaskStatus.inProgress
        ? GtColors.statusCobalt
        : GtColors.mutedBorder;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: AnimatedContainer(
        duration: GtMotion.durationOrZero(
          context,
          const Duration(milliseconds: 260),
        ),
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
        decoration: BoxDecoration(
          color: isDone ? GtColors.completedRowBg : GtColors.surfaceWhite,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isDone ? GtColors.softDivider : GtColors.cardBorder,
          ),
          boxShadow: isDone
              ? null
              : [
                  BoxShadow(
                    color: GtColors.ink.withValues(alpha: 0.05),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 3.5,
                margin: const EdgeInsets.symmetric(vertical: 2),
                decoration: BoxDecoration(
                  color: accentColor,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 6),
              Center(
                child: GtSparkCheckbox(
                  checked: isDone,
                  enabled: canToggle,
                  isBusy: isBusy,
                  semanticLabel:
                      '${isDone ? 'Mark not done' : 'Mark done'}: ${task.title}',
                  onTap: onToggle,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              task.title,
                              style:
                                  GtTheme.body(
                                    size: 15,
                                    weight: FontWeight.w600,
                                    color: isDone
                                        ? GtColors.mutedInk
                                        : GtColors.ink,
                                    height: 1.3,
                                  ).copyWith(
                                    decoration: isDone
                                        ? TextDecoration.lineThrough
                                        : null,
                                    decorationColor: GtColors.mutedInk,
                                  ),
                            ),
                          ),
                        ),
                        if (onStatusSelected != null && canToggle)
                          PopupMenuButton<TaskStatus>(
                            tooltip: 'Move status',
                            enabled: !isBusy,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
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
                          )
                        else
                          const SizedBox(width: 6),
                      ],
                    ),
                    if (milestoneName != null || assigneeName != null) ...[
                      const SizedBox(height: 5),
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (assigneeName != null)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  GtInitialsAvatar(
                                    displayName: assigneeName!,
                                    size: 20,
                                    background: GtColors.softBlush,
                                    foreground: GtColors.burgundy,
                                    fontSize: 9.5,
                                  ),
                                  const SizedBox(width: 5),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 135,
                                    ),
                                    child: Text(
                                      assigneeName!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GtTheme.body(
                                        size: 12.5,
                                        weight: FontWeight.w500,
                                        color: GtColors.mutedInk,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            if (assigneeName != null && milestoneName != null)
                              Text(
                                '·',
                                style: GtTheme.body(
                                  size: 12.5,
                                  weight: FontWeight.w700,
                                  color: GtColors.mutedBorder,
                                ),
                              ),
                            if (milestoneName != null)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.flag_outlined,
                                    size: 13,
                                    color: GtColors.mutedInk,
                                  ),
                                  const SizedBox(width: 4),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 146,
                                    ),
                                    child: Text(
                                      milestoneName!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GtTheme.body(
                                        size: 12.5,
                                        color: GtColors.mutedInk,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (showStatusChip)
                                GtStatusChip(
                                  label: task.status.label,
                                  foreground: isDone
                                      ? GtColors.statusNavyDeep
                                      : task.status == TaskStatus.inProgress
                                      ? GtColors.statusCobalt
                                      : GtColors.mutedInk,
                                  background:
                                      isDone ||
                                          task.status == TaskStatus.inProgress
                                      ? GtColors.statusBlueBg
                                      : GtColors.softDivider,
                                  icon: isDone
                                      ? Icons.check_circle_outline_rounded
                                      : task.status == TaskStatus.inProgress
                                      ? Icons.timelapse_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                ),
                              GtPriorityBars.fromTaskPriority(task.priority),
                              if (isOverdue)
                                const GtLateBadge(label: 'OVERDUE'),
                            ],
                          ),
                        ),
                        if (dueText != null) ...[
                          const SizedBox(width: 8),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.event_outlined,
                                size: 13,
                                color:
                                    !isDone &&
                                        (isOverdue ||
                                            task.priority == TaskPriority.high)
                                    ? GtColors.supportingRed
                                    : GtColors.mutedInk,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                dueText,
                                style: GtTheme.body(
                                  size: 12.5,
                                  weight: FontWeight.w700,
                                  tabular: true,
                                  color:
                                      !isDone &&
                                          (isOverdue ||
                                              task.priority ==
                                                  TaskPriority.high)
                                      ? GtColors.supportingRed
                                      : GtColors.mutedInk,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
