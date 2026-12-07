import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_error.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/meeting_models.dart';
import '../../data/models/task_models.dart';
import '../../data/models/team_models.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../widgets/gt_illustrations.dart';
import '../widgets/gt_logo.dart';
import '../widgets/gt_states.dart';

/// Student meeting list and creation flow, scoped to the selected team.
class MeetingsScreen extends StatefulWidget {
  const MeetingsScreen({
    super.key,
    required this.session,
    required this.workspace,
  });

  final SessionController session;
  final WorkspaceController workspace;

  @override
  State<MeetingsScreen> createState() => _MeetingsScreenState();
}

class _MeetingsScreenState extends State<MeetingsScreen> {
  List<ProjectMeeting> _meetings = const [];
  String? _teamId;
  String? _userId;
  int _generation = 0;
  bool _loading = true;
  String? _error;
  String _filter = 'All';

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_sessionChanged);
    _sessionChanged();
  }

  @override
  void dispose() {
    widget.session.removeListener(_sessionChanged);
    super.dispose();
  }

  void _sessionChanged() {
    final nextTeamId = widget.session.selectedTeam?.id;
    final nextUserId = widget.session.currentUser?.id;
    if (_teamId == nextTeamId && _userId == nextUserId) return;
    _generation++;
    final generation = _generation;
    _teamId = nextTeamId;
    _userId = nextUserId;
    _meetings = const [];
    _error = null;
    _loading = nextTeamId != null;
    if (mounted) setState(() {});
    if (nextTeamId != null) unawaited(_load(nextTeamId, generation));
  }

  Future<void> _load(String teamId, int generation) async {
    try {
      final meetings = await widget.session.meetingRepository.listMeetings(
        teamId,
      );
      if (!mounted || generation != _generation) return;
      final ordered = meetings.toList()
        ..sort((a, b) => b.meetingAt.compareTo(a.meetingAt));
      setState(() {
        _meetings = ordered;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = 'Meetings could not be loaded. Try again.';
      });
    }
  }

  Future<void> _refresh() async {
    final teamId = _teamId;
    if (teamId == null) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    await _load(teamId, generation);
  }

  Future<void> _createMeeting() async {
    final teamId = _teamId;
    if (teamId == null) return;
    final created = await showDialog<ProjectMeeting>(
      context: context,
      builder: (_) => _MeetingEditorDialog(
        onSave: (title, meetingAt, notes) =>
            widget.session.meetingRepository.createMeeting(
              teamId: teamId,
              title: title,
              meetingAt: meetingAt,
              notes: notes,
            ),
      ),
    );
    if (created == null || !mounted || teamId != _teamId) return;
    setState(() {
      _meetings = [..._meetings, created]
        ..sort((a, b) => b.meetingAt.compareTo(a.meetingAt));
    });
    _message('Meeting saved.');
  }

  void _openMeeting(ProjectMeeting meeting) {
    Navigator.of(context).push<void>(
      GtTheme.pageRoute<void>(
        builder: (_) => MeetingDetailScreen(
          session: widget.session,
          workspace: widget.workspace,
          meeting: meeting,
          onMeetingUpdated: (updated) {
            if (!mounted || updated.teamId != _teamId) return;
            setState(() {
              _meetings = _meetings
                  .map((value) => value.id == updated.id ? updated : value)
                  .toList(growable: false);
            });
          },
          onMeetingDeleted: (deletedId) {
            if (!mounted) return;
            setState(() {
              _meetings = _meetings
                  .where((value) => value.id != deletedId)
                  .toList(growable: false);
            });
          },
        ),
      ),
    );
  }

  void _message(String value) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) {
    final team = widget.session.selectedTeam;
    final now = DateTime.now();
    final filtered = _meetings
        .where((meeting) {
          final upcoming = !meeting.meetingAt.isBefore(now);
          return switch (_filter) {
            'Upcoming' => upcoming,
            'Past' => !upcoming,
            _ => true,
          };
        })
        .toList(growable: false);

    return Scaffold(
      backgroundColor: GtColors.offWhite,
      appBar: AppBar(
        title: const Text('Meetings'),
        actions: [
          IconButton(
            key: const Key('meetings_refresh'),
            tooltip: 'Refresh meetings',
            onPressed: _loading ? null : _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            key: const Key('meetings_create'),
            tooltip: 'New meeting',
            onPressed: team == null ? null : _createMeeting,
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: Stack(
        children: [
          const Positioned.fill(
            child: GtCanvasBackdrop(variant: GtCanvasVariant.meetings),
          ),
          _teamId == null
              ? const _MeetingNotice(
                  icon: Icons.groups_outlined,
                  title: 'Choose a team',
                  message: 'Meetings appear here when you have an active team.',
                )
              : RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(
                    key: const Key('meetings_list'),
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
                    children: [
                      _MeetingIntro(teamName: team?.name ?? 'Team workspace'),
                      const SizedBox(height: 16),
                      _FilterRow(
                        values: const ['All', 'Upcoming', 'Past'],
                        selected: _filter,
                        onSelected: (value) => setState(() => _filter = value),
                      ),
                      const SizedBox(height: 16),
                      if (_loading && _meetings.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 48),
                          child: GtLoadingState(message: 'Loading meetings…'),
                        )
                      else if (_error != null && _meetings.isEmpty)
                        _MeetingError(message: _error!, onRetry: _refresh)
                      else if (filtered.isEmpty)
                        _MeetingNotice(
                          icon: Icons.event_note_outlined,
                          artKind: GtEmptyArtKind.meetings,
                          title: _filter == 'All'
                              ? 'No meetings yet'
                              : 'No ${_filter.toLowerCase()} meetings',
                          message: _filter == 'All'
                              ? 'Log notes, decisions, and next actions.'
                              : 'Try another filter or record a meeting for your team.',
                          actionLabel: _filter == 'All'
                              ? 'Create meeting'
                              : null,
                          onAction: _filter == 'All' ? _createMeeting : null,
                        )
                      else ...[
                        if (_error != null) ...[
                          _InlineWarning(message: _error!, onRetry: _refresh),
                          const SizedBox(height: 12),
                        ],
                        for (final meeting in filtered)
                          _MeetingCard(
                            meeting: meeting,
                            now: now,
                            onTap: () => _openMeeting(meeting),
                          ),
                      ],
                    ],
                  ),
                ),
        ],
      ),
    );
  }
}

class MeetingDetailScreen extends StatefulWidget {
  const MeetingDetailScreen({
    super.key,
    required this.session,
    required this.workspace,
    required this.meeting,
    required this.onMeetingUpdated,
    required this.onMeetingDeleted,
  });

  final SessionController session;
  final WorkspaceController workspace;
  final ProjectMeeting meeting;
  final ValueChanged<ProjectMeeting> onMeetingUpdated;
  final ValueChanged<String> onMeetingDeleted;

  @override
  State<MeetingDetailScreen> createState() => _MeetingDetailScreenState();
}

class _MeetingDetailScreenState extends State<MeetingDetailScreen> {
  late ProjectMeeting _meeting;
  List<MeetingDecision> _decisions = const [];
  List<MeetingActionItem> _actions = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;
  int _generation = 0;
  String? _loadedTeamId;

  @override
  void initState() {
    super.initState();
    _meeting = widget.meeting;
    widget.session.addListener(_teamChanged);
    _teamChanged();
  }

  @override
  void dispose() {
    widget.session.removeListener(_teamChanged);
    super.dispose();
  }

  bool get _authorizedView =>
      widget.session.selectedTeam?.id == _meeting.teamId &&
      widget.session.currentUser != null;

  bool get _isLeader => widget.session.isCurrentUserTeamLeader;

  void _teamChanged() {
    final teamId = _authorizedView ? _meeting.teamId : null;
    if (_loadedTeamId == teamId) return;
    _loadedTeamId = teamId;
    final generation = ++_generation;
    _decisions = const [];
    _actions = const [];
    _error = null;
    _loading = teamId != null;
    if (mounted) setState(() {});
    if (teamId != null) unawaited(_load(teamId, generation));
  }

  Future<void> _load(String teamId, int generation) async {
    try {
      final values = await Future.wait<Object>([
        widget.session.meetingRepository.getMeeting(
          teamId: teamId,
          meetingId: _meeting.id,
        ),
        widget.session.meetingRepository.listDecisions(
          teamId: teamId,
          meetingId: _meeting.id,
        ),
        widget.session.meetingRepository.listActionItems(
          teamId: teamId,
          meetingId: _meeting.id,
        ),
      ]);
      if (!mounted || generation != _generation || !_authorizedView) return;
      setState(() {
        _meeting = values[0] as ProjectMeeting;
        _decisions = values[1] as List<MeetingDecision>;
        _actions = values[2] as List<MeetingActionItem>;
        _loading = false;
        _error = null;
      });
    } on ApiException catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _error = 'Meeting notes could not be loaded. Try again.';
      });
    }
  }

  Future<void> _refresh() async {
    if (!_authorizedView) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    await _load(_meeting.teamId, generation);
  }

  Future<void> _editMeeting() async {
    if (!_authorizedView || !_isLeader || _busy) return;
    final updated = await showDialog<ProjectMeeting>(
      context: context,
      builder: (_) => _MeetingEditorDialog(
        initial: _meeting,
        onSave: (title, meetingAt, notes) =>
            widget.session.meetingRepository.updateMeeting(
              teamId: _meeting.teamId,
              meetingId: _meeting.id,
              changes: {
                'title': title,
                'meeting_at': meetingAt.toUtc().toIso8601String(),
                'notes': notes,
              },
            ),
      ),
    );
    if (updated == null || !mounted || !_authorizedView) return;
    setState(() => _meeting = updated);
    widget.onMeetingUpdated(updated);
    _message('Meeting updated.');
  }

  Future<void> _deleteMeeting() async {
    if (!_authorizedView || !_isLeader || _busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this meeting?'),
        content: const Text(
          'Its notes, decisions and action items will also be removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep meeting'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || !_authorizedView || _busy) return;
    setState(() => _busy = true);
    try {
      await widget.session.meetingRepository.deleteMeeting(
        teamId: _meeting.teamId,
        meetingId: _meeting.id,
      );
      if (!mounted || !_authorizedView) return;
      widget.onMeetingDeleted(_meeting.id);
      Navigator.of(context).pop();
    } on ApiException catch (error) {
      _message(error.message);
    } catch (_) {
      _message('The meeting could not be deleted. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addDecision() async {
    if (!_authorizedView || _busy) return;
    final description = await _showDescriptionDialog(
      context: context,
      title: 'Record a decision',
      label: 'Decision',
      actionLabel: 'Save decision',
    );
    if (description == null || !mounted || !_authorizedView || _busy) return;
    setState(() => _busy = true);
    try {
      final decision = await widget.session.meetingRepository.createDecision(
        teamId: _meeting.teamId,
        meetingId: _meeting.id,
        description: description,
      );
      if (!mounted || !_authorizedView) return;
      setState(() => _decisions = [..._decisions, decision]);
      _message('Decision recorded.');
    } on ApiException catch (error) {
      _message(error.message);
    } catch (_) {
      _message('The decision could not be saved. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editAction(MeetingActionItem? existing) async {
    if (!_authorizedView || _busy) return;
    final userId = widget.session.currentUser?.id;
    if (existing != null && !_isLeader && existing.createdBy != userId) return;
    final team = widget.session.selectedTeam;
    if (team == null) return;
    final saved = await showDialog<MeetingActionItem>(
      context: context,
      builder: (_) => _ActionItemEditorDialog(
        team: team,
        tasks: widget.workspace.tasks
            .where((task) => task.teamId == _meeting.teamId)
            .toList(growable: false),
        currentUserId: userId,
        initial: existing,
        onSave: (description, assigneeId, dueAt, taskId) {
          if (existing == null) {
            return widget.session.meetingRepository.createActionItem(
              teamId: _meeting.teamId,
              meetingId: _meeting.id,
              description: description,
              assigneeId: assigneeId,
              dueAt: dueAt,
              taskId: taskId,
            );
          }
          return widget.session.meetingRepository.updateActionItem(
            teamId: _meeting.teamId,
            meetingId: _meeting.id,
            actionItemId: existing.id,
            changes: {
              'description': description,
              'assignee_id': assigneeId,
              'due_at': dueAt.toUtc().toIso8601String(),
              'task_id': taskId,
            },
          );
        },
      ),
    );
    if (saved == null || !mounted || !_authorizedView || _busy) return;
    setState(() {
      _actions = [
        for (final value in _actions)
          if (value.id != saved.id) value,
        saved,
      ]..sort((a, b) => a.dueAt.compareTo(b.dueAt));
    });
    _message(existing == null ? 'Action item added.' : 'Action item updated.');
  }

  Future<void> _deleteAction(MeetingActionItem action) async {
    if (!_authorizedView || _busy) return;
    final userId = widget.session.currentUser?.id;
    if (!_isLeader && action.createdBy != userId) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete action item?'),
        content: Text(action.description),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || !_authorizedView || _busy) return;
    setState(() => _busy = true);
    try {
      await widget.session.meetingRepository.deleteActionItem(
        teamId: _meeting.teamId,
        meetingId: _meeting.id,
        actionItemId: action.id,
      );
      if (!mounted || !_authorizedView) return;
      setState(() {
        _actions = _actions
            .where((value) => value.id != action.id)
            .toList(growable: false);
      });
      _message('Action item deleted.');
    } on ApiException catch (error) {
      _message(error.message);
    } catch (_) {
      _message('The action item could not be deleted. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String value) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  @override
  Widget build(BuildContext context) {
    final team = widget.session.selectedTeam;
    if (!_authorizedView || team == null) {
      return Scaffold(
        backgroundColor: GtColors.offWhite,
        appBar: AppBar(title: const Text('Meeting')),
        body: const _MeetingNotice(
          icon: Icons.groups_outlined,
          title: 'Team changed',
          message: 'Go back and open a meeting from the selected team.',
        ),
      );
    }
    final userId = widget.session.currentUser?.id;
    return Scaffold(
      backgroundColor: GtColors.offWhite,
      appBar: AppBar(
        title: const Text('Meeting notes'),
        actions: [
          IconButton(
            tooltip: 'Refresh meeting notes',
            onPressed: _loading ? null : _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
          if (_isLeader)
            PopupMenuButton<String>(
              tooltip: 'Meeting options',
              onSelected: (value) {
                if (value == 'edit') unawaited(_editMeeting());
                if (value == 'delete') unawaited(_deleteMeeting());
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit meeting')),
                PopupMenuItem(value: 'delete', child: Text('Delete meeting')),
              ],
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('meeting_add_action'),
        onPressed: _busy ? null : () => _editAction(null),
        icon: const Icon(Icons.add_task_rounded),
        label: const Text('Action item'),
      ),
      body: Stack(
        children: [
          const Positioned.fill(
            child: GtCanvasBackdrop(variant: GtCanvasVariant.meetings),
          ),
          RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 104),
              children: [
                _MeetingHeaderCard(meeting: _meeting),
                const SizedBox(height: 16),
                _SectionHeader(
                  title: 'Discussion notes',
                  icon: Icons.notes_rounded,
                  action: _isLeader
                      ? TextButton.icon(
                          key: const Key('meeting_edit_notes'),
                          onPressed: _busy ? null : _editMeeting,
                          icon: const Icon(Icons.edit_outlined, size: 17),
                          label: const Text('Edit'),
                        )
                      : null,
                ),
                _NotesCard(notes: _meeting.notes),
                const SizedBox(height: 20),
                _SectionHeader(
                  title: 'Decisions',
                  icon: Icons.gavel_rounded,
                  action: TextButton.icon(
                    key: const Key('meeting_add_decision'),
                    onPressed: _busy ? null : _addDecision,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add'),
                  ),
                ),
                if (_loading && _decisions.isEmpty && _actions.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: GtRingSpinner(
                        size: 28,
                        color: GtColors.burgundy,
                        strokeWidth: 3,
                      ),
                    ),
                  )
                else if (_error != null &&
                    _decisions.isEmpty &&
                    _actions.isEmpty)
                  _MeetingError(message: _error!, onRetry: _refresh)
                else if (_decisions.isEmpty)
                  const _SectionEmpty(
                    icon: Icons.lightbulb_outline_rounded,
                    text: 'No decisions recorded yet.',
                  )
                else
                  for (final decision in _decisions)
                    _DecisionCard(decision: decision),
                const SizedBox(height: 20),
                _SectionHeader(
                  title: 'Action items',
                  icon: Icons.assignment_turned_in_outlined,
                  subtitle: 'Commitments stay separate from task status.',
                ),
                if (_actions.isEmpty)
                  const _SectionEmpty(
                    icon: Icons.checklist_rounded,
                    text: 'No action items yet. Add an owner and due date.',
                  )
                else
                  for (final action in _actions)
                    _ActionCard(
                      action: action,
                      team: team,
                      tasks: widget.workspace.tasks,
                      canEdit: _isLeader || action.createdBy == userId,
                      onEdit: () => _editAction(action),
                      onDelete: () => _deleteAction(action),
                    ),
                if (_error != null &&
                    (_decisions.isNotEmpty || _actions.isNotEmpty))
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: _InlineWarning(message: _error!, onRetry: _refresh),
                  ),
                if (_busy)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: LinearProgressIndicator(),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MeetingEditorDialog extends StatefulWidget {
  const _MeetingEditorDialog({this.initial, required this.onSave});

  final ProjectMeeting? initial;
  final Future<ProjectMeeting> Function(
    String title,
    DateTime meetingAt,
    String notes,
  )
  onSave;

  @override
  State<_MeetingEditorDialog> createState() => _MeetingEditorDialogState();
}

class _MeetingEditorDialogState extends State<_MeetingEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _notes;
  late DateTime _meetingAt;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.initial?.title ?? '');
    _notes = TextEditingController(text: widget.initial?.notes ?? '');
    _meetingAt =
        widget.initial?.meetingAt.toLocal() ??
        DateTime.now().add(const Duration(hours: 1));
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = DateTime.now();
    final earliest = DateTime(today.year - 5);
    final latest = DateTime(today.year + 5);
    final picked = await showDatePicker(
      context: context,
      initialDate: _meetingAt,
      firstDate: _meetingAt.isBefore(earliest) ? _meetingAt : earliest,
      lastDate: _meetingAt.isAfter(latest) ? _meetingAt : latest,
    );
    if (picked != null && mounted) {
      setState(() {
        _meetingAt = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _meetingAt.hour,
          _meetingAt.minute,
        );
      });
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_meetingAt),
    );
    if (picked != null && mounted) {
      setState(() {
        _meetingAt = DateTime(
          _meetingAt.year,
          _meetingAt.month,
          _meetingAt.day,
          picked.hour,
          picked.minute,
        );
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final meeting = await widget.onSave(
        _title.text.trim(),
        _meetingAt,
        _notes.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(meeting);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Meeting could not be saved.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.initial == null ? 'New meeting' : 'Edit meeting'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  key: const Key('meeting_title_input'),
                  controller: _title,
                  maxLength: 200,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Meeting title'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a title'
                      : null,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('meeting_pick_date'),
                        onPressed: _saving ? null : _pickDate,
                        icon: const Icon(Icons.calendar_month_outlined),
                        label: Text(
                          DateFormat('d MMM yyyy').format(_meetingAt),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('meeting_pick_time'),
                        onPressed: _saving ? null : _pickTime,
                        icon: const Icon(Icons.schedule_rounded),
                        label: Text(DateFormat('h:mm a').format(_meetingAt)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: const Key('meeting_notes_input'),
                  controller: _notes,
                  maxLines: 5,
                  maxLength: 20000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Discussion notes',
                    alignLabelWithHint: true,
                  ),
                ),
                if (_error != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _error!,
                      style: GtTheme.body(
                        size: 12,
                        color: GtColors.supportingRed,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('meeting_save_button'),
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(widget.initial == null ? 'Save meeting' : 'Save changes'),
        ),
      ],
    );
  }
}

class _ActionItemEditorDialog extends StatefulWidget {
  const _ActionItemEditorDialog({
    required this.team,
    required this.tasks,
    required this.currentUserId,
    required this.onSave,
    this.initial,
  });

  final Team team;
  final List<TaskItem> tasks;
  final String? currentUserId;
  final MeetingActionItem? initial;
  final Future<MeetingActionItem> Function(
    String description,
    String assigneeId,
    DateTime dueAt,
    String? taskId,
  )
  onSave;

  @override
  State<_ActionItemEditorDialog> createState() =>
      _ActionItemEditorDialogState();
}

class _ActionItemEditorDialogState extends State<_ActionItemEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _description;
  late String? _assigneeId;
  late String _taskId;
  late DateTime _dueAt;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _description = TextEditingController(
      text: widget.initial?.description ?? '',
    );
    final memberIds = widget.team.members
        .map((member) => member.userId)
        .toList();
    _assigneeId =
        widget.initial?.assigneeId ??
        (memberIds.contains(widget.currentUserId)
            ? widget.currentUserId
            : memberIds.isEmpty
            ? null
            : memberIds.first);
    _taskId = widget.initial?.taskId ?? '';
    _dueAt =
        widget.initial?.dueAt.toLocal() ??
        DateTime.now().add(const Duration(days: 1));
  }

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final earliest = DateTime(now.year - 5);
    final latest = DateTime(now.year + 10);
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueAt,
      firstDate: _dueAt.isBefore(earliest) ? _dueAt : earliest,
      lastDate: _dueAt.isAfter(latest) ? _dueAt : latest,
    );
    if (picked != null && mounted) {
      setState(() {
        _dueAt = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _dueAt.hour,
          _dueAt.minute,
        );
      });
    }
  }

  Future<void> _pickDueTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_dueAt),
    );
    if (picked != null && mounted) {
      setState(() {
        _dueAt = DateTime(
          _dueAt.year,
          _dueAt.month,
          _dueAt.day,
          picked.hour,
          picked.minute,
        );
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving) return;
    final assigneeId = _assigneeId;
    if (assigneeId == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final action = await widget.onSave(
        _description.text.trim(),
        assigneeId,
        _dueAt,
        _taskId.isEmpty ? null : _taskId,
      );
      if (mounted) Navigator.of(context).pop(action);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Action item could not be saved.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final members = widget.team.members;
    final tasks = widget.tasks
        .where((task) => task.teamId == widget.team.id)
        .toList();
    final existingTaskId = widget.initial?.taskId;
    final preserveExistingTask =
        existingTaskId != null &&
        !tasks.any((task) => task.id == existingTaskId);
    return AlertDialog(
      title: Text(
        widget.initial == null ? 'New action item' : 'Edit action item',
      ),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  key: const Key('meeting_action_description'),
                  controller: _description,
                  maxLength: 4000,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Commitment'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter an action'
                      : null,
                ),
                DropdownButtonFormField<String>(
                  key: const Key('meeting_action_assignee'),
                  isExpanded: true,
                  initialValue: _assigneeId,
                  decoration: const InputDecoration(labelText: 'Assign to'),
                  items: [
                    for (final member in members)
                      DropdownMenuItem(
                        value: member.userId,
                        child: Text(
                          member.displayName,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  validator: (value) =>
                      value == null ? 'Choose an owner' : null,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _assigneeId = value),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : _pickDueDate,
                        icon: const Icon(Icons.event_outlined),
                        label: Text(DateFormat('d MMM yyyy').format(_dueAt)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : _pickDueTime,
                        icon: const Icon(Icons.schedule_rounded),
                        label: Text(DateFormat('h:mm a').format(_dueAt)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  key: const Key('meeting_action_task'),
                  isExpanded: true,
                  initialValue:
                      tasks.any((task) => task.id == _taskId) ||
                          preserveExistingTask
                      ? _taskId
                      : '',
                  decoration: const InputDecoration(
                    labelText: 'Link an existing task (optional)',
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('No linked task'),
                    ),
                    if (preserveExistingTask)
                      DropdownMenuItem(
                        value: existingTaskId,
                        child: const Text('Keep existing task link'),
                      ),
                    for (final task in tasks)
                      DropdownMenuItem(
                        value: task.id,
                        child: Text(
                          task.title,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _taskId = value ?? ''),
                ),
                if (tasks.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'No team tasks are available to link.',
                      style: GtTheme.body(size: 12, color: GtColors.mutedInk),
                    ),
                  ),
                if (_error != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _error!,
                      style: GtTheme.body(
                        size: 12,
                        color: GtColors.supportingRed,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('meeting_action_save'),
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save action'),
        ),
      ],
    );
  }
}

Future<String?> _showDescriptionDialog({
  required BuildContext context,
  required String title,
  required String label,
  required String actionLabel,
}) => showDialog<String>(
  context: context,
  builder: (_) => _MeetingDescriptionDialog(
    title: title,
    label: label,
    actionLabel: actionLabel,
  ),
);

class _MeetingDescriptionDialog extends StatefulWidget {
  const _MeetingDescriptionDialog({
    required this.title,
    required this.label,
    required this.actionLabel,
  });

  final String title;
  final String label;
  final String actionLabel;

  @override
  State<_MeetingDescriptionDialog> createState() =>
      _MeetingDescriptionDialogState();
}

class _MeetingDescriptionDialogState extends State<_MeetingDescriptionDialog> {
  final _formKey = GlobalKey<FormState>();
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _formKey,
        child: TextFormField(
          key: const Key('meeting_decision_input'),
          controller: _controller,
          maxLength: 4000,
          maxLines: 4,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: widget.label),
          validator: (value) =>
              value == null || value.trim().isEmpty ? 'Enter a decision' : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (_formKey.currentState!.validate()) {
              Navigator.pop(context, _controller.text.trim());
            }
          },
          child: Text(widget.actionLabel),
        ),
      ],
    );
  }
}

class _MeetingIntro extends StatelessWidget {
  const _MeetingIntro({required this.teamName});

  final String teamName;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(GtTheme.radiusFeatureCard),
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [GtColors.statusNavy, GtColors.statusNavyDeep],
          ),
          boxShadow: [
            BoxShadow(
              color: GtColors.statusNavy.withValues(alpha: 0.16),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Stack(
          children: [
            const Positioned.fill(child: GtNavyBackdrop()),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    teamName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GtTheme.body(
                      size: 12,
                      weight: FontWeight.w600,
                      color: const Color(0xFFDDE6F7),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Keep the team in sync',
                    style: GtTheme.display(
                      size: 20,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'Meeting notes, decisions and next actions in one place.',
                    style: GtTheme.body(
                      size: 13,
                      color: const Color(0xFFDDE6F7),
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MeetingCard extends StatelessWidget {
  const _MeetingCard({
    required this.meeting,
    required this.now,
    required this.onTap,
  });

  final ProjectMeeting meeting;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final localTime = meeting.meetingAt.toLocal();
    final upcoming = !meeting.meetingAt.isBefore(now);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      color: GtColors.surfaceWhite,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(GtTheme.radiusMedium),
        side: const BorderSide(color: GtColors.cardBorder),
      ),
      child: InkWell(
        key: Key('meeting_${meeting.id}'),
        borderRadius: BorderRadius.circular(GtTheme.radiusMedium),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 58,
                decoration: BoxDecoration(
                  color: upcoming ? GtColors.softBlush : GtColors.warmSurface,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      DateFormat('d').format(localTime),
                      style: GtTheme.display(size: 18, weight: FontWeight.w800),
                    ),
                    Text(
                      DateFormat('MMM').format(localTime),
                      style: GtTheme.body(
                        size: 12,
                        weight: FontWeight.w700,
                        color: GtColors.mutedInk,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            meeting.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: GtTheme.body(
                              size: 14,
                              weight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          upcoming
                              ? Icons.event_available_outlined
                              : Icons.event_note_outlined,
                          size: 16,
                          color: upcoming
                              ? GtColors.burgundy
                              : GtColors.mutedInk,
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${DateFormat('EEE, d MMM').format(localTime)} · ${DateFormat('h:mm a').format(localTime)}',
                      style: GtTheme.body(size: 12, color: GtColors.mutedInk),
                    ),
                    if (meeting.notes.trim().isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        meeting.notes.trim(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GtTheme.body(size: 12, color: GtColors.mutedInk),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded, color: GtColors.mutedInk),
            ],
          ),
        ),
      ),
    );
  }
}

class _MeetingHeaderCard extends StatelessWidget {
  const _MeetingHeaderCard({required this.meeting});

  final ProjectMeeting meeting;

  @override
  Widget build(BuildContext context) {
    final localTime = meeting.meetingAt.toLocal();
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: GtColors.surfaceWhite,
        borderRadius: BorderRadius.circular(GtTheme.radiusFeatureCard),
        border: const Border(
          left: BorderSide(color: GtColors.burgundy, width: 4),
        ),
        boxShadow: [
          BoxShadow(
            color: GtColors.ink.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            DateFormat('EEEE, d MMMM · h:mm a').format(localTime),
            style: GtTheme.body(
              size: 12,
              weight: FontWeight.w600,
              color: GtColors.burgundy,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            meeting.title,
            style: GtTheme.display(size: 21, weight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _NotesCard extends StatelessWidget {
  const _NotesCard({required this.notes});

  final String notes;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: GtColors.surfaceWhite,
        borderRadius: BorderRadius.circular(GtTheme.radiusMedium),
        border: Border.all(color: GtColors.cardBorder),
      ),
      child: Text(
        notes.trim().isEmpty ? 'No notes have been added yet.' : notes,
        style: GtTheme.body(
          size: 14,
          color: notes.trim().isEmpty ? GtColors.mutedInk : GtColors.ink,
          height: 1.45,
        ),
      ),
    );
  }
}

class _DecisionCard extends StatelessWidget {
  const _DecisionCard({required this.decision});

  final MeetingDecision decision;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: GtColors.surfaceWhite,
        borderRadius: BorderRadius.circular(GtTheme.radiusControl),
        border: Border.all(color: GtColors.cardBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.check_circle_outline_rounded,
            color: GtColors.burgundy,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              decision.description,
              style: GtTheme.body(size: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.action,
    required this.team,
    required this.tasks,
    required this.canEdit,
    required this.onEdit,
    required this.onDelete,
  });

  final MeetingActionItem action;
  final Team team;
  final List<TaskItem> tasks;
  final bool canEdit;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final owner =
        team.memberById(action.assigneeId)?.displayName ?? 'Team member';
    final matchingTasks = tasks
        .where((task) => task.id == action.taskId && task.teamId == team.id)
        .toList();
    final linkedTask = matchingTasks.isEmpty ? null : matchingTasks.first;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: GtColors.surfaceWhite,
        borderRadius: BorderRadius.circular(GtTheme.radiusControl),
        border: Border.all(color: GtColors.cardBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.radio_button_unchecked_rounded,
              color: GtColors.statusNavy,
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  action.description,
                  style: GtTheme.body(
                    size: 13,
                    weight: FontWeight.w600,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '$owner · Due ${DateFormat('d MMM, h:mm a').format(action.dueAt.toLocal())}',
                  style: GtTheme.body(size: 12, color: GtColors.mutedInk),
                ),
                if (action.taskId != null) ...[
                  const SizedBox(height: 5),
                  Text(
                    'Linked task: ${linkedTask?.title ?? 'Existing team task'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GtTheme.body(
                      size: 12,
                      weight: FontWeight.w600,
                      color: GtColors.statusNavy,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (canEdit)
            PopupMenuButton<String>(
              tooltip: 'Action item options',
              onSelected: (value) => value == 'edit' ? onEdit() : onDelete(),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
              icon: const Icon(Icons.more_vert_rounded, size: 20),
            ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.icon,
    this.action,
    this.subtitle,
  });

  final String title;
  final IconData icon;
  final Widget? action;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, color: GtColors.burgundy, size: 19),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GtTheme.display(size: 16, weight: FontWeight.w700),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: GtTheme.body(size: 12, color: GtColors.mutedInk),
                  ),
              ],
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

class _MeetingNotice extends StatelessWidget {
  const _MeetingNotice({
    required this.icon,
    required this.title,
    required this.message,
    this.artKind,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final GtEmptyArtKind? artKind;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (artKind != null)
              GtEmptyIllustration(kind: artKind!, size: 132)
            else
              Container(
                width: 60,
                height: 60,
                decoration: const BoxDecoration(
                  color: GtColors.softBlush,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 28, color: GtColors.burgundy),
              ),
            const SizedBox(height: 12),
            Text(
              title,
              style: GtTheme.display(size: 18, weight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: GtTheme.body(
                size: 13,
                color: GtColors.mutedInk,
                height: 1.4,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.add_rounded),
                label: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MeetingError extends StatelessWidget {
  const _MeetingError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => _MeetingNotice(
    icon: Icons.cloud_off_outlined,
    title: 'Could not load meetings',
    message: message,
    actionLabel: 'Try again',
    onAction: onRetry,
  );
}

class _InlineWarning extends StatelessWidget {
  const _InlineWarning({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: GtColors.errorBg,
        borderRadius: BorderRadius.circular(GtTheme.radiusControl),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              message,
              style: GtTheme.body(size: 12, color: GtColors.supportingRed),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _SectionEmpty extends StatelessWidget {
  const _SectionEmpty({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: GtColors.warmSurface,
        borderRadius: BorderRadius.circular(GtTheme.radiusControl),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: GtColors.mutedInk),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: GtTheme.body(size: 12, color: GtColors.mutedInk),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterRow extends StatelessWidget {
  const _FilterRow({
    required this.values,
    required this.selected,
    required this.onSelected,
  });

  final List<String> values;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final value in values) ...[
            ChoiceChip(
              key: Key('meeting_filter_$value'),
              label: Text(value),
              selected: selected == value,
              onSelected: (_) => onSelected(value),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}
