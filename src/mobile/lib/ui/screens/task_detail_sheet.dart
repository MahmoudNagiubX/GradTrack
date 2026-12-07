import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_error.dart';
import '../../core/storage/picked_file_helper.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/milestone_models.dart';
import '../../data/models/task_models.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../widgets/gt_animations.dart';
import '../widgets/gt_logo.dart';
import '../widgets/gt_states.dart';
import 'focus_screen.dart';

enum _TaskCollaborationTab { comments, files, activity }

/// Full-height detail sheet for a task (`ms_task.dc.html`, `ms_task_edit.dc.html`,
/// `ms_task_comments.dc.html`, `ms_task_files.dc.html`, `ms_task_activity.dc.html`).
class TaskDetailSheet extends StatefulWidget {
  const TaskDetailSheet({
    super.key,
    required this.session,
    required this.workspace,
    required this.taskId,
    this.testPlatformOverride,
  });

  final SessionController session;
  final WorkspaceController workspace;
  final String taskId;
  final TargetPlatform? testPlatformOverride;

  @override
  State<TaskDetailSheet> createState() => _TaskDetailSheetState();
}

class _TaskDetailSheetState extends State<TaskDetailSheet> {
  final _commentController = TextEditingController();
  final _checklistController = TextEditingController();

  int _loadGeneration = 0;
  TaskDetail? _detail;
  List<TaskComment> _comments = const [];
  List<TaskActivity> _activity = const [];
  List<TaskAttachment> _attachments = const [];
  bool _loading = true;
  bool _updatingStatus = false;
  bool _postingComment = false;
  bool _addingChecklist = false;
  bool _uploadingAttachment = false;
  final Set<String> _busyChecklistIds = <String>{};
  final Set<String> _downloadingAttachmentIds = <String>{};
  _TaskCollaborationTab _collabTab = _TaskCollaborationTab.comments;
  String? _error;
  String? _attachmentError;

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
    final teamId = team.id;
    final gen = ++_loadGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<dynamic>([
        widget.session.taskRepository.getTaskDetail(
          teamId: teamId,
          taskId: widget.taskId,
        ),
        widget.session.taskRepository.listComments(
          teamId: teamId,
          taskId: widget.taskId,
        ),
        widget.session.taskRepository.listActivity(
          teamId: teamId,
          taskId: widget.taskId,
        ),
        widget.session.taskRepository.listAttachments(
          teamId: teamId,
          taskId: widget.taskId,
        ),
      ]);
      if (!mounted ||
          gen != _loadGeneration ||
          widget.session.selectedTeam?.id != teamId) {
        return;
      }
      setState(() {
        _detail = results[0] as TaskDetail;
        _comments = results[1] as List<TaskComment>;
        _activity = results[2] as List<TaskActivity>;
        _attachments = results[3] as List<TaskAttachment>;
      });
    } on ApiException catch (e) {
      if (!mounted || gen != _loadGeneration) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted && gen == _loadGeneration) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _changeStatus(TaskItem task, TaskStatus next) async {
    if (_updatingStatus || widget.workspace.isTaskBusy(task.id)) return;
    setState(() => _updatingStatus = true);
    try {
      await widget.workspace.setTaskStatus(task, next);
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _updatingStatus = false);
    }
  }

  Future<void> _toggleChecklist(TaskChecklistItem item) async {
    final team = widget.session.selectedTeam;
    if (team == null || _busyChecklistIds.contains(item.id)) return;
    setState(() => _busyChecklistIds.add(item.id));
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
    } finally {
      if (mounted) setState(() => _busyChecklistIds.remove(item.id));
    }
  }

  Future<void> _editChecklistItemText(TaskChecklistItem item) async {
    final team = widget.session.selectedTeam;
    if (team == null || !widget.session.isCurrentUserTeamLeader) return;
    final updated = await showDialog<bool>(
      context: context,
      builder: (_) => _ChecklistItemEditDialog(
        item: item,
        onSave: (text) => widget.session.taskRepository.updateChecklistItem(
          teamId: team.id,
          taskId: widget.taskId,
          itemId: item.id,
          itemText: text,
        ),
      ),
    );
    if (updated == true && mounted) {
      await _load();
    }
  }

  Future<void> _addChecklistItem() async {
    final team = widget.session.selectedTeam;
    final text = _checklistController.text.trim();
    if (team == null || text.isEmpty || _addingChecklist) return;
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
    if (team == null || content.isEmpty || _postingComment) return;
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

  Future<void> _uploadAttachment() async {
    final team = widget.session.selectedTeam;
    if (team == null || _uploadingAttachment) return;
    setState(() {
      _uploadingAttachment = true;
      _attachmentError = null;
    });
    try {
      final outcome = await PickedFileHelper.pickBoundedFile(
        testPlatformOverride: widget.testPlatformOverride,
      );
      if (!mounted) return;
      if (outcome.cancelled) return;
      if (outcome.pickerFailed) {
        setState(
          () => _attachmentError =
              'Could not open file picker. Please try again.',
        );
        return;
      }
      if (outcome.invalidType) {
        setState(
          () => _attachmentError = 'Unsupported file type. Allowed: .pdf, .docx, .pptx, .png, .jpg, .zip, .txt.',
        );
        return;
      }
      if (outcome.tooLarge) {
        setState(
          () => _attachmentError = 'File exceeds the 20 MiB upload limit.',
        );
        return;
      }
      if (!outcome.hasFile) {
        setState(
          () => _attachmentError = 'Selected file is empty or unreadable.',
        );
        return;
      }

      await widget.session.taskRepository.uploadAttachment(
        teamId: team.id,
        taskId: widget.taskId,
        filename: outcome.filename!,
        bytes: outcome.bytes!,
        contentType: outcome.mediaType,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Uploaded ${outcome.filename!}.')));
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _attachmentError = e.message);
    } finally {
      if (mounted) setState(() => _uploadingAttachment = false);
    }
  }

  Future<void> _downloadAttachment(TaskAttachment attachment) async {
    final team = widget.session.selectedTeam;
    if (team == null || _downloadingAttachmentIds.contains(attachment.id)) {
      return;
    }
    setState(() {
      _downloadingAttachmentIds.add(attachment.id);
      _attachmentError = null;
    });
    try {
      final bytes = await widget.session.taskRepository.downloadAttachment(
        teamId: team.id,
        taskId: widget.taskId,
        attachmentId: attachment.id,
      );
      if (!mounted) return;
      if (bytes == null) {
        setState(
          () =>
              _attachmentError = 'Attachment could not be found on the server.',
        );
        return;
      }
      await showGtDownloadedFileDialog(
        context: context,
        filename: attachment.originalFilename,
        mediaType: attachment.mediaType,
        bytes: bytes,
        saveDialogTitle: 'Save attachment copy',
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _attachmentError = e.message);
    } finally {
      if (mounted) {
        setState(() => _downloadingAttachmentIds.remove(attachment.id));
      }
    }
  }

  Future<void> _openEditTaskSheet(TaskItem task) async {
    final team = widget.session.selectedTeam;
    if (team == null ||
        team.members.isEmpty ||
        !widget.session.isCurrentUserTeamLeader) {
      return;
    }

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: GtColors.surfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => TaskFormSheet(
        session: widget.session,
        workspace: widget.workspace,
        existingTask: task,
      ),
    );

    if (saved == true && mounted) {
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLeader = widget.session.isCurrentUserTeamLeader;
    final isStudent = widget.session.currentUser?.isStudent ?? false;
    final isMember = widget.session.isCurrentUserTeamMember;

    return DraggableScrollableSheet(
      initialChildSize: 0.9,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: GtColors.offWhite,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: SafeArea(
            top: false,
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
                            _buildHeader(
                              _detail!.task,
                              isStudent: isStudent,
                              isLeader: isLeader,
                            ),
                            const SizedBox(height: 16),
                            _buildChecklist(
                              _detail!,
                              canToggle: widget.workspace.canToggleTask(
                                _detail!.task,
                              ),
                              canEditText: isLeader,
                              canAdd: isLeader,
                            ),
                            if (_detail!.subtasks.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              _buildSubtasks(_detail!.subtasks),
                            ],
                            const SizedBox(height: 16),
                            _buildCollaborationCard(
                              canWrite: isStudent && isMember,
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(
    TaskItem task, {
    required bool isStudent,
    required bool isLeader,
  }) {
    final canEditStatus = widget.workspace.canToggleTask(task);
    final statusLocked =
        _updatingStatus || widget.workspace.isTaskBusy(task.id);
    final assigneeName = widget.workspace.memberName(task.assigneeId);
    final milestoneName = widget.workspace.milestoneName(task.milestoneId);
    final isOverdue = task.isOverdueAt(DateTime.now().toUtc());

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
              if (milestoneName != null) ...[
                const Icon(
                  Icons.flag_outlined,
                  size: 14,
                  color: GtColors.mutedInk,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    milestoneName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GtTheme.body(
                      size: 12,
                      weight: FontWeight.w600,
                      color: GtColors.mutedInk,
                    ),
                  ),
                ),
              ] else
                const Spacer(),
              if (isLeader)
                IconButton(
                  key: const Key('task_detail_edit_button'),
                  tooltip: 'Edit task',
                  onPressed: () => _openEditTaskSheet(task),
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
              if (isStudent)
                TextButton.icon(
                  key: const Key('task_detail_focus_button'),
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
          if (isOverdue) ...[
            const SizedBox(height: 6),
            const GtLateBadge(label: 'OVERDUE'),
          ],
          const SizedBox(height: 8),
          Text(task.title, style: GtTheme.display(size: 20)),
          if (task.description != null &&
              task.description!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              task.description!,
              style: GtTheme.body(size: 14, color: GtColors.mutedInk),
            ),
          ],
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: GtColors.offWhite,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: GtColors.cardBorder),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _MetaCell(
                        label: 'Status',
                        child: GtStatusChip(
                          label: task.status.label,
                          foreground: task.isDone
                              ? GtColors.statusNavyDeep
                              : task.status == TaskStatus.inProgress
                              ? GtColors.statusCobalt
                              : GtColors.burgundy,
                          background:
                              task.isDone ||
                                  task.status == TaskStatus.inProgress
                              ? GtColors.statusBlueBg
                              : GtColors.softBlush,
                          icon: task.isDone
                              ? Icons.check_circle_outline_rounded
                              : task.status == TaskStatus.inProgress
                              ? Icons.timelapse_rounded
                              : Icons.radio_button_unchecked_rounded,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _MetaCell(
                        label: 'Priority',
                        child: GtPriorityBars.fromTaskPriority(task.priority),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _MetaCell(
                        label: 'Assignee',
                        child: Row(
                          children: [
                            GtInitialsAvatar(
                              displayName: assigneeName,
                              size: 24,
                              background: GtColors.softBlush,
                              foreground: GtColors.burgundy,
                              fontSize: 10.5,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                assigneeName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GtTheme.body(
                                  size: 13,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _MetaCell(
                        label: 'Due & estimate',
                        child: Text(
                          task.dueAt != null
                              ? '${DateFormat('d MMM · HH:mm').format(task.dueAt!.toLocal())}${task.estimatedMinutes != null ? ' · ${task.estimatedMinutes}m' : ''}'
                              : (task.estimatedMinutes != null
                                    ? '${task.estimatedMinutes}m estimate'
                                    : 'No deadline'),
                          style: GtTheme.body(
                            size: 13,
                            weight: FontWeight.w600,
                            color: isOverdue
                                ? GtColors.supportingRed
                                : GtColors.ink,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (canEditStatus) ...[
            const SizedBox(height: 14),
            Text(
              'STATUS',
              style: GtTheme.body(
                size: 12,
                weight: FontWeight.w700,
                color: GtColors.mutedInk,
                letterSpacing: 1.0,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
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
                  onSelected: selected || statusLocked
                      ? null
                      : (_) => _changeStatus(task, s),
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
    required bool canEditText,
    required bool canAdd,
  }) {
    final doneCount = detail.checklistItems.where((i) => i.isDone).length;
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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Checklist', style: GtTheme.display(size: 16)),
              if (detail.checklistItems.isNotEmpty)
                Text(
                  '$doneCount of ${detail.checklistItems.length}',
                  style: GtTheme.body(
                    size: 12,
                    weight: FontWeight.w700,
                    color: GtColors.mutedInk,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (detail.checklistItems.isEmpty)
            Text(
              'No checklist items yet.',
              style: GtTheme.body(size: 13, color: GtColors.mutedInk),
            )
          else
            ...detail.checklistItems.map((item) {
              final busy = _busyChecklistIds.contains(item.id);
              return Row(
                children: [
                  Expanded(
                    child: Material(
                      type: MaterialType.transparency,
                      child: CheckboxListTile(
                        value: item.isDone,
                        onChanged: canToggle && !busy
                            ? (_) => _toggleChecklist(item)
                            : null,
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: GtColors.burgundy,
                        title: Text(
                          item.itemText,
                          style:
                              GtTheme.body(
                                size: 14,
                                color: item.isDone
                                    ? GtColors.mutedInk
                                    : GtColors.ink,
                              ).copyWith(
                                decoration: item.isDone
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                        ),
                      ),
                    ),
                  ),
                  if (busy)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: GtRingSpinner(size: 16),
                    )
                  else if (canEditText)
                    IconButton(
                      key: Key('checklist_edit_${item.id}'),
                      tooltip: 'Edit checklist item',
                      onPressed: () => _editChecklistItemText(item),
                      icon: const Icon(
                        Icons.edit_outlined,
                        size: 18,
                        color: GtColors.mutedInk,
                      ),
                    ),
                ],
              );
            }),
          if (canAdd) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('checklist_add_field'),
                    controller: _checklistController,
                    enabled: !_addingChecklist,
                    decoration: const InputDecoration(
                      hintText: 'Add checklist item',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  key: const Key('checklist_add_button'),
                  onPressed: _addingChecklist ? null : _addChecklistItem,
                  style: IconButton.styleFrom(
                    backgroundColor: GtColors.burgundy,
                    foregroundColor: GtColors.surfaceWhite,
                  ),
                  icon: _addingChecklist
                      ? const GtRingSpinner(
                          size: 16,
                          color: GtColors.surfaceWhite,
                        )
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
          Text(
            'Subtasks (${subtasks.length})',
            style: GtTheme.display(size: 16),
          ),
          const SizedBox(height: 10),
          ...subtasks.map(
            (sub) => InkWell(
              onTap: () {
                showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => TaskDetailSheet(
                    session: widget.session,
                    workspace: widget.workspace,
                    taskId: sub.id,
                    testPlatformOverride: widget.testPlatformOverride,
                  ),
                );
              },
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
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
          ),
        ],
      ),
    );
  }

  Widget _buildCollaborationCard({required bool canWrite}) {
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
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: GtColors.softDivider,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                _CollabTab(
                  key: const Key('task_tab_comments'),
                  label: 'Comments (${_comments.length})',
                  selected: _collabTab == _TaskCollaborationTab.comments,
                  onTap: () => setState(
                    () => _collabTab = _TaskCollaborationTab.comments,
                  ),
                ),
                _CollabTab(
                  key: const Key('task_tab_files'),
                  label: 'Files (${_attachments.length})',
                  selected: _collabTab == _TaskCollaborationTab.files,
                  onTap: () =>
                      setState(() => _collabTab = _TaskCollaborationTab.files),
                ),
                _CollabTab(
                  key: const Key('task_tab_activity'),
                  label: 'Activity (${_activity.length})',
                  selected: _collabTab == _TaskCollaborationTab.activity,
                  onTap: () => setState(
                    () => _collabTab = _TaskCollaborationTab.activity,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_collabTab == _TaskCollaborationTab.comments)
            _buildCommentsBody(canWrite)
          else if (_collabTab == _TaskCollaborationTab.files)
            _buildFilesBody(canWrite)
          else
            _buildActivityBody(),
        ],
      ),
    );
  }

  Widget _buildCommentsBody(bool canComment) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_comments.isEmpty)
          Text(
            'No comments yet.',
            style: GtTheme.body(size: 13, color: GtColors.mutedInk),
          )
        else
          ..._comments.map(
            (c) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GtInitialsAvatar(
                    displayName: c.authorName,
                    size: 28,
                    background: GtColors.softBlush,
                    foreground: GtColors.burgundy,
                    fontSize: 11.5,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: GtColors.offWhite,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: GtColors.cardBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  c.authorName,
                                  style: GtTheme.body(
                                    size: 13,
                                    weight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                DateFormat('d MMM · HH:mm')
                                    .format(c.createdAt.toLocal()),
                                style: GtTheme.body(
                                  size: 12,
                                  color: GtColors.mutedInk,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(c.content, style: GtTheme.body(size: 14)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (canComment) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('task_comment_field'),
                  controller: _commentController,
                  enabled: !_postingComment,
                  decoration: const InputDecoration(
                    hintText: 'Write a comment…',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                key: const Key('task_comment_submit'),
                onPressed: _postingComment ? null : _postComment,
                style: IconButton.styleFrom(
                  backgroundColor: GtColors.burgundy,
                  foregroundColor: GtColors.surfaceWhite,
                ),
                icon: _postingComment
                    ? const GtRingSpinner(
                        size: 16,
                        color: GtColors.surfaceWhite,
                      )
                    : const Icon(Icons.send_rounded, size: 18),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildFilesBody(bool canUpload) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_attachmentError != null) ...[
          GtErrorBanner(message: _attachmentError!),
          const SizedBox(height: 12),
        ],
        if (_attachments.isEmpty)
          Text(
            'No files attached yet.',
            style: GtTheme.body(size: 13, color: GtColors.mutedInk),
          )
        else
          ..._attachments.map((a) {
            final isImage = a.mediaType.startsWith('image/');
            final downloading = _downloadingAttachmentIds.contains(a.id);
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: GtColors.offWhite,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: GtColors.cardBorder),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: isImage
                          ? GtColors.softBlush
                          : GtColors.softDivider,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      isImage
                          ? Icons.image_outlined
                          : Icons.description_outlined,
                      size: 20,
                      color: GtColors.burgundy,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          a.originalFilename,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GtTheme.body(
                            size: 13,
                            weight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${PickedFileHelper.formatByteSize(a.fileSizeBytes)} · ${a.uploaderName}',
                          style: GtTheme.body(
                            size: 12,
                            color: GtColors.mutedInk,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: Key('task_attachment_download_${a.id}'),
                    tooltip: 'Download attachment',
                    onPressed: downloading
                        ? null
                        : () => _downloadAttachment(a),
                    icon: downloading
                        ? const GtRingSpinner(size: 18)
                        : const Icon(Icons.download_rounded, size: 20),
                  ),
                ],
              ),
            );
          }),
        if (canUpload) ...[
          const SizedBox(height: 6),
          OutlinedButton.icon(
            key: const Key('task_upload_attachment_button'),
            onPressed: _uploadingAttachment ? null : _uploadAttachment,
            icon: _uploadingAttachment
                ? const GtRingSpinner(size: 16)
                : const Icon(Icons.upload_file_rounded, size: 18),
            label: Text(
              _uploadingAttachment
                  ? 'Uploading attachment…'
                  : 'Attach file (max 20 MiB)',
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildActivityBody() {
    if (_activity.isEmpty) {
      return Text(
        'No activity recorded.',
        style: GtTheme.body(size: 13, color: GtColors.mutedInk),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: _activity.reversed.map((a) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GtInitialsAvatar(
                displayName: a.actorName,
                size: 26,
                background: GtColors.softDivider,
                foreground: GtColors.ink,
                fontSize: 11,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${a.actorName} · ${a.details ?? a.eventType}',
                      style: GtTheme.body(size: 13.5, color: GtColors.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      DateFormat('d MMM · HH:mm').format(a.createdAt.toLocal()),
                      style: GtTheme.body(size: 12, color: GtColors.mutedInk),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

class _MetaCell extends StatelessWidget {
  const _MetaCell({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: GtTheme.body(size: 12, color: GtColors.mutedInk)),
        const SizedBox(height: 4),
        child,
      ],
    );
  }
}

class TaskFormSheet extends StatefulWidget {
  const TaskFormSheet({
    super.key,
    required this.session,
    required this.workspace,
    this.existingTask,
  });

  final SessionController session;
  final WorkspaceController workspace;
  final TaskItem? existingTask;

  @override
  State<TaskFormSheet> createState() => _TaskFormSheetState();
}

class _TaskFormSheetState extends State<TaskFormSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _descController;
  late final TextEditingController _estimateController;
  late String _selectedAssigneeId;
  late TaskPriority _selectedPriority;
  String? _selectedMilestoneId;
  DateTime? _selectedDue;
  String? _errorMsg;
  int _shakeTrigger = 0;
  bool _submitting = false;

  bool get _isEdit => widget.existingTask != null;
  String get _prefix => _isEdit ? 'edit_task' : 'task_form';

  @override
  void initState() {
    super.initState();
    final task = widget.existingTask;
    final members = widget.session.selectedTeam?.members ?? const [];
    _titleController = TextEditingController(text: task?.title ?? '');
    _descController = TextEditingController(text: task?.description ?? '');
    _estimateController = TextEditingController(
      text: task?.estimatedMinutes?.toString() ?? '',
    );
    if (task != null && members.any((m) => m.userId == task.assigneeId)) {
      _selectedAssigneeId = task.assigneeId;
    } else {
      _selectedAssigneeId = members.isNotEmpty ? members.first.userId : '';
    }
    _selectedPriority = task?.priority ?? TaskPriority.medium;
    _selectedMilestoneId = task?.milestoneId;
    _selectedDue = task?.dueAt?.toLocal();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _estimateController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final trimmedTitle = _titleController.text.trim();
    if (trimmedTitle.isEmpty) {
      setState(() {
        _errorMsg = 'Enter a task title.';
        _shakeTrigger++;
      });
      return;
    }
    final estRaw = _estimateController.text.trim();
    int? parsedEstimate;
    if (estRaw.isNotEmpty) {
      parsedEstimate = int.tryParse(estRaw);
      if (parsedEstimate == null ||
          parsedEstimate < 1 ||
          parsedEstimate > 525600) {
        setState(() {
          _errorMsg = 'Estimate must be between 1 and 525600 minutes.';
          _shakeTrigger++;
        });
        return;
      }
    }

    setState(() {
      _submitting = true;
      _errorMsg = null;
    });
    try {
      final task = widget.existingTask;
      if (task == null) {
        await widget.workspace.createTask(
          title: trimmedTitle,
          description: _descController.text,
          assigneeId: _selectedAssigneeId,
          priority: _selectedPriority,
          dueAt: _selectedDue,
          estimatedMinutes: parsedEstimate,
          milestoneId: _selectedMilestoneId,
        );
      } else {
        final descTrimmed = _descController.text.trim();
        await widget.workspace.updateTask(
          taskId: task.id,
          title: trimmedTitle,
          description: descTrimmed,
          clearDescription: descTrimmed.isEmpty && task.description != null,
          assigneeId: _selectedAssigneeId,
          priority: _selectedPriority,
          dueAt: _selectedDue,
          clearDueAt: _selectedDue == null && task.dueAt != null,
          estimatedMinutes: parsedEstimate,
          clearEstimatedMinutes:
              parsedEstimate == null && task.estimatedMinutes != null,
          milestoneId: _selectedMilestoneId,
          clearMilestoneId:
              _selectedMilestoneId == null && task.milestoneId != null,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _errorMsg = e.message;
          _shakeTrigger++;
        });
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final defaultFirst = today.subtract(const Duration(days: 30));
    final defaultLast = today.add(const Duration(days: 365));
    final initialLocal =
        _selectedDue?.toLocal() ?? today.add(const Duration(days: 3));
    final initialDate = DateTime(
      initialLocal.year,
      initialLocal.month,
      initialLocal.day,
    );
    final firstDate = initialDate.isBefore(defaultFirst)
        ? initialDate
        : defaultFirst;
    final lastDate = initialDate.isAfter(defaultLast)
        ? initialDate
        : defaultLast;
    final picked = await showDatePicker(
      context: context,
      firstDate: firstDate,
      lastDate: lastDate,
      initialDate: initialDate,
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDue = DateTime(picked.year, picked.month, picked.day, 23, 59);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final members = widget.session.selectedTeam?.members ?? const [];
    final milestones = widget.workspace.milestones;
    final media = MediaQuery.of(context);
    final availableHeight =
        media.size.height -
        media.viewInsets.bottom -
        media.viewPadding.top -
        16;
    final maxHeight = math.min(
      media.size.height * 0.92,
      math.max(240.0, availableHeight),
    );
    final validAssignee = members.any((m) => m.userId == _selectedAssigneeId)
        ? _selectedAssigneeId
        : null;

    final priorityField = DropdownButtonFormField<TaskPriority>(
      key: Key('${_prefix}_priority_dropdown'),
      isExpanded: true,
      initialValue: _selectedPriority,
      decoration: const InputDecoration(labelText: 'Priority'),
      items: TaskPriority.values
          .map(
            (p) => DropdownMenuItem(
              value: p,
              child: Row(
                children: [
                  GtPriorityBars.fromTaskPriority(p, showLabel: false),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(p.label, overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
            ),
          )
          .toList(),
      onChanged: _submitting
          ? null
          : (v) {
              if (v != null) {
                setState(() => _selectedPriority = v);
              }
            },
    );

    final estimateField = TextField(
      key: Key('${_prefix}_estimate_field'),
      controller: _estimateController,
      enabled: !_submitting,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      decoration: InputDecoration(
        labelText: 'Est. minutes',
        hintText: _isEdit ? 'Clear to remove' : '45',
      ),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 12, 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: GtColors.dotInactive,
                          borderRadius: BorderRadius.circular(9),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: GtColors.softBlush,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            _isEdit
                                ? Icons.edit_note_rounded
                                : Icons.add_task_rounded,
                            size: 20,
                            color: GtColors.burgundy,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _isEdit ? 'EDIT TASK' : 'NEW TEAM TASK',
                                style: GtTheme.body(
                                  size: 11.5,
                                  weight: FontWeight.w700,
                                  color: GtColors.burgundy,
                                  letterSpacing: 1.2,
                                ),
                              ),
                              Text(
                                _isEdit ? 'Edit task' : 'Create team task',
                                style: GtTheme.display(size: 20),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          key: Key('${_prefix}_close_button'),
                          tooltip: 'Close',
                          onPressed: _submitting
                              ? null
                              : () => Navigator.pop(context, false),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_errorMsg != null) ...[
                        GtShakeError(
                          shakeTrigger: _shakeTrigger,
                          child: GtErrorBanner(message: _errorMsg!),
                        ),
                        const SizedBox(height: 12),
                      ],
                      const _TaskFormSectionLabel('DETAILS'),
                      const SizedBox(height: 8),
                      TextField(
                        key: Key('${_prefix}_title_field'),
                        controller: _titleController,
                        enabled: !_submitting,
                        maxLength: 200,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: 'Task title',
                          hintText: _isEdit
                              ? null
                              : 'Implement task board filtering',
                          counterText: '',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        key: Key('${_prefix}_description_field'),
                        controller: _descController,
                        enabled: !_submitting,
                        maxLines: _isEdit ? 3 : 2,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Description (optional)',
                          alignLabelWithHint: true,
                        ),
                      ),
                      const SizedBox(height: 16),
                      const _TaskFormSectionLabel('ASSIGNMENT & SCHEDULE'),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        key: Key('${_prefix}_assignee_dropdown'),
                        isExpanded: true,
                        initialValue: validAssignee,
                        decoration: const InputDecoration(
                          labelText: 'Assignee',
                        ),
                        items: members
                            .map(
                              (m) => DropdownMenuItem(
                                value: m.userId,
                                child: Text(
                                  m.displayName,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: _submitting
                            ? null
                            : (v) {
                                if (v != null) {
                                  setState(() => _selectedAssigneeId = v);
                                }
                              },
                      ),
                      const SizedBox(height: 10),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final textScale = MediaQuery.textScalerOf(context)
                              .scale(1.0);
                          final stack =
                              constraints.maxWidth < 310 || textScale > 1.25;
                          if (stack) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                priorityField,
                                const SizedBox(height: 10),
                                estimateField,
                              ],
                            );
                          }
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: priorityField),
                              const SizedBox(width: 10),
                              Expanded(child: estimateField),
                            ],
                          );
                        },
                      ),
                      if (milestones.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String?>(
                          key: Key('${_prefix}_milestone_dropdown'),
                          isExpanded: true,
                          initialValue:
                              milestones.any(
                                (m) => m.id == _selectedMilestoneId,
                              )
                              ? _selectedMilestoneId
                              : null,
                          decoration: InputDecoration(
                            labelText: _isEdit
                                ? 'Linked milestone'
                                : 'Linked milestone (optional)',
                          ),
                          items: <DropdownMenuItem<String?>>[
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('None'),
                            ),
                            ...milestones.map(
                              (Milestone m) => DropdownMenuItem<String?>(
                                value: m.id,
                                child: Text(
                                  m.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                          onChanged: _submitting
                              ? null
                              : (v) => setState(() => _selectedMilestoneId = v),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              key: Key('${_prefix}_due_button'),
                              onPressed: _submitting ? null : _pickDueDate,
                              style: OutlinedButton.styleFrom(
                                alignment: Alignment.centerLeft,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                minimumSize: const Size(48, 48),
                              ),
                              icon: Icon(
                                Icons.event_outlined,
                                size: 18,
                                color: _selectedDue != null
                                    ? GtColors.burgundy
                                    : GtColors.mutedInk,
                              ),
                              label: Text(
                                _selectedDue == null
                                    ? 'Set due date (optional)'
                                    : 'Due ${DateFormat('EEE d MMM').format(_selectedDue!)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          if (_selectedDue != null) ...[
                            const SizedBox(width: 8),
                            IconButton(
                              key: Key('${_prefix}_clear_due'),
                              tooltip: 'Clear due date',
                              onPressed: _submitting
                                  ? null
                                  : () => setState(() => _selectedDue = null),
                              style: IconButton.styleFrom(
                                backgroundColor: GtColors.softBlush,
                                foregroundColor: GtColors.burgundy,
                                minimumSize: const Size(44, 44),
                              ),
                              icon: const Icon(Icons.close_rounded, size: 18),
                            ),
                          ],
                        ],
                      ),
                      if (_isEdit) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: GtColors.softBlush,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.lock_outline_rounded,
                                size: 18,
                                color: GtColors.burgundy,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Only the Team Lead can reassign or edit task details.',
                                  style: GtTheme.body(
                                    size: 12,
                                    weight: FontWeight.w500,
                                    color: GtColors.ink,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _submitting
                            ? null
                            : () => Navigator.pop(context, false),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        key: Key(
                          _isEdit
                              ? 'edit_task_save_button'
                              : 'task_form_submit_button',
                        ),
                        onPressed: _submitting ? null : _submit,
                        child: _submitting
                            ? Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const GtRingSpinner(
                                    size: 18,
                                    color: GtColors.surfaceWhite,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(_isEdit ? 'Saving…' : 'Creating…'),
                                ],
                              )
                            : Text(_isEdit ? 'Save changes' : 'Create task'),
                      ),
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

class _TaskFormSectionLabel extends StatelessWidget {
  const _TaskFormSectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: GtTheme.body(
        size: 12,
        weight: FontWeight.w700,
        color: GtColors.mutedInk,
        letterSpacing: 1.1,
      ),
    );
  }
}

class _ChecklistItemEditDialog extends StatefulWidget {
  const _ChecklistItemEditDialog({required this.item, required this.onSave});

  final TaskChecklistItem item;
  final Future<void> Function(String text) onSave;

  @override
  State<_ChecklistItemEditDialog> createState() =>
      _ChecklistItemEditDialogState();
}

class _ChecklistItemEditDialogState extends State<_ChecklistItemEditDialog> {
  late final TextEditingController _controller;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.item.itemText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: GtColors.surfaceWhite,
      title: Text('Edit checklist item', style: GtTheme.display(size: 18)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            GtErrorBanner(message: _error!),
            const SizedBox(height: 10),
          ],
          TextField(
            key: Key('checklist_edit_field_${widget.item.id}'),
            controller: _controller,
            enabled: !_saving,
            maxLength: 300,
            decoration: const InputDecoration(
              labelText: 'Item text',
              counterText: '',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: Key('checklist_edit_save_${widget.item.id}'),
          onPressed: _saving
              ? null
              : () async {
                  final trimmed = _controller.text.trim();
                  if (trimmed.isEmpty) {
                    setState(() => _error = 'Enter checklist item text.');
                    return;
                  }
                  setState(() {
                    _saving = true;
                    _error = null;
                  });
                  try {
                    await widget.onSave(trimmed);
                    if (context.mounted) Navigator.pop(context, true);
                  } on ApiException catch (e) {
                    if (context.mounted) setState(() => _error = e.message);
                  } finally {
                    if (context.mounted) setState(() => _saving = false);
                  }
                },
          child: Text(_saving ? 'Saving…' : 'Save'),
        ),
      ],
    );
  }
}

class _CollabTab extends StatelessWidget {
  const _CollabTab({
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
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 36,
          decoration: BoxDecoration(
            color: selected ? GtColors.surfaceWhite : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GtTheme.body(
              size: 12,
              weight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? GtColors.burgundy : GtColors.mutedInk,
            ),
          ),
        ),
      ),
    );
  }
}
