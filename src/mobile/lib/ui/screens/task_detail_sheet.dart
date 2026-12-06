import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_error.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/task_models.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../widgets/gt_logo.dart';
import '../widgets/gt_states.dart';
import 'focus_screen.dart';

/// Bottom sheet / full-height detail view for a task (`GET /teams/{team_id}/tasks/{task_id}`).
class TaskDetailSheet extends StatefulWidget {
  const TaskDetailSheet({
    super.key,
    required this.session,
    required this.workspace,
    required this.taskId,
  });

  final SessionController session;
  final WorkspaceController workspace;
  final String taskId;

  @override
  State<TaskDetailSheet> createState() => _TaskDetailSheetState();
}

class _TaskDetailSheetState extends State<TaskDetailSheet> {
  final _commentController = TextEditingController();
  final _checklistController = TextEditingController();

  TaskDetail? _detail;
  List<TaskComment> _comments = const [];
  List<TaskActivity> _activity = const [];
  bool _loading = true;
  bool _postingComment = false;
  bool _addingChecklist = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _commentController.dispose();
    _checklistController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final team = widget.session.selectedTeam;
    if (team == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<dynamic>([
        widget.session.taskRepository.getTaskDetail(
          teamId: team.id,
          taskId: widget.taskId,
        ),
        widget.session.taskRepository.listComments(
          teamId: team.id,
          taskId: widget.taskId,
        ),
        widget.session.taskRepository.listActivity(
          teamId: team.id,
          taskId: widget.taskId,
        ),
      ]);
      if (!mounted) return;
      setState(() {
        _detail = results[0] as TaskDetail;
        _comments = results[1] as List<TaskComment>;
        _activity = results[2] as List<TaskActivity>;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _changeStatus(TaskItem task, TaskStatus next) async {
    try {
      await widget.workspace.setTaskStatus(task, next);
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _toggleChecklist(TaskChecklistItem item) async {
    final team = widget.session.selectedTeam;
    if (team == null) return;
    try {
      await widget.session.taskRepository.updateChecklistItem(
        teamId: team.id,
        taskId: widget.taskId,
        itemId: item.id,
        isDone: !item.isDone,
      );
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _addChecklistItem() async {
    final team = widget.session.selectedTeam;
    final text = _checklistController.text.trim();
    if (team == null || text.isEmpty) return;
    setState(() => _addingChecklist = true);
    try {
      await widget.session.taskRepository.addChecklistItem(
        teamId: team.id,
        taskId: widget.taskId,
        itemText: text,
      );
      _checklistController.clear();
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _addingChecklist = false);
    }
  }

  Future<void> _postComment() async {
    final team = widget.session.selectedTeam;
    final content = _commentController.text.trim();
    if (team == null || content.isEmpty) return;
    setState(() => _postingComment = true);
    try {
      await widget.session.taskRepository.addComment(
        teamId: team.id,
        taskId: widget.taskId,
        content: content,
      );
      _commentController.clear();
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _postingComment = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLeader = widget.session.isCurrentUserTeamLeader;
    final isStudent = widget.session.currentUser?.isStudent ?? false;
    final isMember = widget.session.isCurrentUserTeamMember;

    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: GtColors.offWhite,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: GtColors.mutedBorder,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Expanded(
                child: _loading
                    ? const GtLoadingState(message: 'Loading task details…')
                    : _error != null
                    ? GtErrorState(
                        title: 'Could not load task',
                        message: _error!,
                        onRetry: _load,
                      )
                    : _detail == null
                    ? const SizedBox.shrink()
                    : ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                        children: [
                          _buildHeader(_detail!.task, isStudent),
                          const SizedBox(height: 16),
                          _buildChecklist(
                            _detail!,
                            canToggle: widget.workspace.canToggleTask(
                              _detail!.task,
                            ),
                            canAdd: isLeader,
                          ),
                          if (_detail!.subtasks.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            _buildSubtasks(_detail!.subtasks),
                          ],
                          const SizedBox(height: 16),
                          _buildComments(isStudent && isMember),
                          const SizedBox(height: 16),
                          _buildActivity(),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeader(TaskItem task, bool isStudent) {
    final canEdit = widget.workspace.canToggleTask(task);
    final assigneeName = widget.workspace.memberName(task.assigneeId);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: GtColors.surfaceWhite,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: GtColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GtStatusChip(
                label: task.priority.label,
                foreground: task.priority == TaskPriority.high
                    ? GtColors.supportingRed
                    : GtColors.mutedInk,
                background: task.priority == TaskPriority.high
                    ? GtColors.errorBg
                    : GtColors.softDivider,
              ),
              const SizedBox(width: 8),
              GtStatusChip(
                label: task.status.label,
                foreground: task.isDone
                    ? GtColors.statusNavyDeep
                    : GtColors.burgundy,
                background: task.isDone
                    ? GtColors.statusBlueBg
                    : GtColors.softBlush,
              ),
              const Spacer(),
              if (isStudent)
                TextButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => FocusScreen(
                          session: widget.session,
                          workspace: widget.workspace,
                          initialTaskId: task.id,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.timer_outlined, size: 16),
                  label: const Text('Focus'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Text(task.title, style: GtTheme.display(size: 20)),
          if (task.description != null &&
              task.description!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              task.description!,
              style: GtTheme.body(size: 14, color: GtColors.mutedInk),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              Text(
                'Assignee: $assigneeName',
                style: GtTheme.body(size: 13, weight: FontWeight.w600),
              ),
              if (task.dueAt != null)
                Text(
                  'Due ${DateFormat('d MMM · HH:mm').format(task.dueAt!.toLocal())}',
                  style: GtTheme.body(size: 13, color: GtColors.mutedInk),
                ),
            ],
          ),
          if (canEdit) ...[
            const SizedBox(height: 14),
            Text(
              'STATUS',
              style: GtTheme.body(
                size: 11,
                weight: FontWeight.w700,
                color: GtColors.mutedInk,
                letterSpacing: 1.0,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: TaskStatus.values.map((s) {
                final selected = s == task.status;
                return ChoiceChip(
                  label: Text(s.label),
                  selected: selected,
                  selectedColor: GtColors.burgundy,
                  labelStyle: GtTheme.body(
                    size: 13,
                    weight: FontWeight.w600,
                    color: selected ? GtColors.surfaceWhite : GtColors.ink,
                  ),
                  onSelected: selected ? null : (_) => _changeStatus(task, s),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildChecklist(
    TaskDetail detail, {
    required bool canToggle,
    required bool canAdd,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: GtColors.surfaceWhite,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: GtColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Checklist', style: GtTheme.display(size: 16)),
          const SizedBox(height: 8),
          if (detail.checklistItems.isEmpty)
            Text(
              'No checklist items yet.',
              style: GtTheme.body(size: 13, color: GtColors.mutedInk),
            )
          else
            ...detail.checklistItems.map((item) {
              return CheckboxListTile(
                value: item.isDone,
                onChanged: canToggle ? (_) => _toggleChecklist(item) : null,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                activeColor: GtColors.burgundy,
                title: Text(
                  item.itemText,
                  style:
                      GtTheme.body(
                        size: 14,
                        color: item.isDone ? GtColors.mutedInk : GtColors.ink,
                      ).copyWith(
                        decoration: item.isDone
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                ),
              );
            }),
          if (canAdd) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _checklistController,
                    decoration: const InputDecoration(
                      hintText: 'Add checklist item',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _addingChecklist ? null : _addChecklistItem,
                  style: IconButton.styleFrom(
                    backgroundColor: GtColors.burgundy,
                    foregroundColor: GtColors.surfaceWhite,
                  ),
                  icon: _addingChecklist
                      ? const GtRingSpinner(size: 16)
                      : const Icon(Icons.add_rounded),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSubtasks(List<TaskItem> subtasks) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: GtColors.surfaceWhite,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: GtColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Subtasks', style: GtTheme.display(size: 16)),
          const SizedBox(height: 10),
          ...subtasks.map(
            (sub) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Icon(
                    sub.isDone
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 18,
                    color: sub.isDone ? GtColors.burgundy : GtColors.mutedInk,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      sub.title,
                      style: GtTheme.body(size: 14, weight: FontWeight.w500),
                    ),
                  ),
                  Text(
                    sub.status.label,
                    style: GtTheme.body(size: 12, color: GtColors.mutedInk),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildComments(bool canComment) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: GtColors.surfaceWhite,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: GtColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Comments (${_comments.length})',
            style: GtTheme.display(size: 16),
          ),
          const SizedBox(height: 10),
          if (_comments.isEmpty)
            Text(
              'No comments yet.',
              style: GtTheme.body(size: 13, color: GtColors.mutedInk),
            )
          else
            ..._comments.map(
              (c) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          c.authorName,
                          style: GtTheme.body(
                            size: 13,
                            weight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          DateFormat('d MMM · HH:mm')
                              .format(c.createdAt.toLocal()),
                          style: GtTheme.body(
                            size: 11,
                            color: GtColors.mutedInk,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(c.content, style: GtTheme.body(size: 14)),
                  ],
                ),
              ),
            ),
          if (canComment) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _commentController,
                    decoration: const InputDecoration(
                      hintText: 'Write a comment…',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _postingComment ? null : _postComment,
                  style: IconButton.styleFrom(
                    backgroundColor: GtColors.burgundy,
                    foregroundColor: GtColors.surfaceWhite,
                  ),
                  icon: _postingComment
                      ? const GtRingSpinner(size: 16)
                      : const Icon(Icons.send_rounded, size: 18),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActivity() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: GtColors.surfaceWhite,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: GtColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Activity', style: GtTheme.display(size: 16)),
          const SizedBox(height: 10),
          if (_activity.isEmpty)
            Text(
              'No activity recorded.',
              style: GtTheme.body(size: 13, color: GtColors.mutedInk),
            )
          else
            ..._activity.reversed
                .take(8)
                .map(
                  (a) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '${a.actorName} · ${a.details ?? a.eventType} (${DateFormat('d MMM HH:mm').format(a.createdAt.toLocal())})',
                      style: GtTheme.body(size: 12, color: GtColors.mutedInk),
                    ),
                  ),
                ),
        ],
      ),
    );
  }
}
