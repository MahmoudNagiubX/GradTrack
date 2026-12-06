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

/// S16 Tasks screen (`m_tasks.dc.html`):
/// Board (`To do`, `In progress`, `Done`), My tasks, and All team views,
/// with permitted status updates and 4-second Undo toast after completion.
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

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
  }

  Future<void> openCreateTaskSheet() async {
    final team = widget.session.selectedTeam;
    if (team == null || team.members.isEmpty) return;

    final titleController = TextEditingController();
    final descController = TextEditingController();
    String selectedAssigneeId = team.members.first.userId;
    TaskPriority selectedPriority = TaskPriority.medium;
    DateTime? selectedDue;
    String? errorMsg;
    bool submitting = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: GtColors.surfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                24 + MediaQuery.of(context).viewInsets.bottom,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Create team task', style: GtTheme.display(size: 20)),
                    const SizedBox(height: 12),
                    if (errorMsg != null) ...[
                      GtErrorBanner(message: errorMsg!),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: titleController,
                      decoration: const InputDecoration(
                        labelText: 'Task title',
                        hintText: 'Implement task board filtering',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: descController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Description (optional)',
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: selectedAssigneeId,
                      decoration: const InputDecoration(labelText: 'Assignee'),
                      items: team.members
                          .map(
                            (m) => DropdownMenuItem(
                              value: m.userId,
                              child: Text(m.displayName),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          setSheetState(() => selectedAssigneeId = v);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<TaskPriority>(
                      isExpanded: true,
                      initialValue: selectedPriority,
                      decoration: const InputDecoration(labelText: 'Priority'),
                      items: TaskPriority.values
                          .map(
                            (p) => DropdownMenuItem(
                              value: p,
                              child: Text(p.label),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          setSheetState(() => selectedPriority = v);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final now = DateTime.now();
                        final picked = await showDatePicker(
                          context: context,
                          firstDate: now.subtract(const Duration(days: 1)),
                          lastDate: now.add(const Duration(days: 365)),
                          initialDate:
                              selectedDue ?? now.add(const Duration(days: 3)),
                        );
                        if (picked != null) {
                          setSheetState(() {
                            selectedDue = DateTime(
                              picked.year,
                              picked.month,
                              picked.day,
                              23,
                              59,
                            );
                          });
                        }
                      },
                      icon: const Icon(Icons.event_outlined, size: 18),
                      label: Text(
                        selectedDue == null
                            ? 'Set due date (optional)'
                            : 'Due ${DateFormat('EEE d MMM').format(selectedDue!)}',
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: submitting
                          ? null
                          : () async {
                              if (titleController.text.trim().isEmpty) {
                                setSheetState(
                                  () => errorMsg = 'Enter a task title.',
                                );
                                return;
                              }
                              setSheetState(() {
                                submitting = true;
                                errorMsg = null;
                              });
                              try {
                                await widget.workspace.createTask(
                                  title: titleController.text,
                                  description: descController.text,
                                  assigneeId: selectedAssigneeId,
                                  priority: selectedPriority,
                                  dueAt: selectedDue,
                                );
                                if (context.mounted) Navigator.pop(context);
                              } on ApiException catch (e) {
                                setSheetState(() => errorMsg = e.message);
                              } finally {
                                setSheetState(() => submitting = false);
                              }
                            },
                      child: Text(submitting ? 'Creating…' : 'Create task'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    titleController.dispose();
    descController.dispose();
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
          return const GtLoadingState(message: 'Loading team tasks…');
        }

        if (widget.workspace.errorMessage != null &&
            widget.workspace.tasks.isEmpty) {
          return GtErrorState(
            title: 'Could not load tasks',
            message: widget.workspace.errorMessage!,
            onRetry: widget.workspace.refreshAll,
          );
        }

        final myTasks = widget.workspace.myTasks;
        final myDone = myTasks.where((t) => t.isDone).length;
        final myTotal = myTasks.length;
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
                      if (widget.session.isCurrentUserTeamLeader)
                        FilledButton.icon(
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
                  ),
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
                    _buildBoardView(widget.workspace.tasks)
                  else if (_mode == TasksTabMode.myTasks)
                    _buildMyTasksView(myTasks)
                  else
                    _buildAllTeamView(widget.workspace.tasks),
                ],
              ),
            ),
            if (undo != null)
              Positioned(
                left: 16,
                right: 16,
                bottom: 14,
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
    if (myTasks.isEmpty) {
      return const GtEmptyState(
        icon: Icons.check_circle_outline_rounded,
        title: 'No tasks assigned to you',
        message: 'Tasks assigned to you by your Team Lead appear here.',
      );
    }

    final openTasks = myTasks.where((t) => !t.isDone).toList();
    final doneTasks = myTasks.where((t) => t.isDone).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ACTIVE (${openTasks.length})',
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
        else
          ...openTasks.map(
            (t) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _TaskCardRow(
                task: t,
                canToggle: widget.workspace.canToggleTask(t),
                isBusy: widget.workspace.isTaskBusy(t.id),
                onToggle: () => _toggleTask(t),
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
                canToggle: widget.workspace.canToggleTask(t),
                isBusy: widget.workspace.isTaskBusy(t.id),
                onToggle: () => _toggleTask(t),
                onTap: () => _openDetail(t),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBoardView(List<TaskItem> allTasks) {
    if (allTasks.isEmpty) {
      return const GtEmptyState(
        icon: Icons.view_kanban_outlined,
        title: 'Board is empty',
        message: 'Team tasks created by your Team Lead will appear across To do, In progress, and Done.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: TaskStatus.values.map((status) {
        final items = allTasks.where((t) => t.status == status).toList();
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
      }).toList(),
    );
  }

  Widget _buildAllTeamView(List<TaskItem> allTasks) {
    if (allTasks.isEmpty) {
      return const GtEmptyState(
        icon: Icons.group_outlined,
        title: 'No team tasks yet',
        message: 'Team tasks assigned across members appear here.',
      );
    }

    return Column(
      children: allTasks
          .map(
            (t) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _TaskCardRow(
                task: t,
                assigneeName: widget.workspace.memberName(t.assigneeId),
                canToggle: widget.workspace.canToggleTask(t),
                isBusy: widget.workspace.isTaskBusy(t.id),
                onToggle: () => _toggleTask(t),
                onTap: () => _openDetail(t),
              ),
            ),
          )
          .toList(),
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
    this.onStatusSelected,
  });

  final TaskItem task;
  final bool canToggle;
  final bool isBusy;
  final VoidCallback onToggle;
  final VoidCallback onTap;
  final String? assigneeName;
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
                            : GtColors.mutedInk,
                        background: isDone
                            ? GtColors.statusBlueBg
                            : GtColors.softDivider,
                        icon: isDone
                            ? Icons.check_circle_outline_rounded
                            : task.status == TaskStatus.inProgress
                            ? Icons.timelapse_rounded
                            : Icons.radio_button_unchecked_rounded,
                      ),
                      GtPriorityBars.fromTaskPriority(task.priority),
                      if (assigneeName != null)
                        Text(
                          assigneeName!,
                          style: GtTheme.body(
                            size: 12,
                            color: GtColors.mutedInk,
                          ),
                        ),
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
