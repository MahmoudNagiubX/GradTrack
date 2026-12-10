import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_error.dart';
import '../../core/storage/picked_file_helper.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/milestone_models.dart';
import '../../data/models/progress_models.dart';
import '../../data/models/submission_models.dart';
import '../../data/models/team_models.dart';
import '../../state/session_controller.dart';
import 'profile_detail_screen.dart';
import '../widgets/gt_illustrations.dart';
import '../widgets/gt_logo.dart';
import '../widgets/gt_progress_ring.dart';
import '../widgets/gt_states.dart';

class SupervisorWorkspaceScreen extends StatefulWidget {
  const SupervisorWorkspaceScreen({super.key, required this.session});

  final SessionController session;

  @override
  State<SupervisorWorkspaceScreen> createState() =>
      _SupervisorWorkspaceScreenState();
}

class _SupervisorWorkspaceScreenState extends State<SupervisorWorkspaceScreen> {
  List<PendingReviewSubmission> _pending = const [];
  bool _loading = true;
  String? _downloadingVersionId;
  bool _deciding = false;
  String? _error;
  int _pendingLoadGen = 0;
  int _teamRefreshTick = 0;

  void _openProfile() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProfileDetailScreen(session: widget.session),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _loadPending();
  }

  Future<void> _loadPending() async {
    final gen = ++_pendingLoadGen;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final pending = await widget.session.milestoneRepository
          .listPendingReviews();
      if (!mounted || gen != _pendingLoadGen) return;
      setState(() => _pending = pending);
    } on ApiException catch (error) {
      if (mounted && gen == _pendingLoadGen) {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted && gen == _pendingLoadGen) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _refreshAll() async {
    await widget.session.refreshTeams();
    if (!mounted) return;
    setState(() => _teamRefreshTick++);
    await _loadPending();
  }

  Future<void> _decide(PendingReviewSubmission item, String decision) async {
    if (_deciding || !mounted) return;
    setState(() => _deciding = true);
    try {
      String? feedback;
      if (decision == 'returned') {
        feedback = await showDialog<String>(
          context: context,
          builder: (_) => _ReturnFeedbackDialog(item: item),
        );
        if (!mounted || feedback == null || feedback.isEmpty) {
          return;
        }
      } else if (decision == 'approved') {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            backgroundColor: GtColors.surfaceWhite,
            title: Text(
              'Approve submission?',
              style: GtTheme.display(size: 18),
            ),
            content: Text(
              'Approve ${item.milestoneName} (v${item.versionNumber}) for ${item.teamName}?',
              style: GtTheme.body(size: 14),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                key: const Key('supervisor_confirm_approve_button'),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Approve'),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true) {
          return;
        }
      }

      await widget.session.milestoneRepository.reviewSubmission(
        teamId: item.teamId,
        milestoneId: item.milestoneId,
        versionId: item.id,
        decision: decision,
        feedback: feedback,
      );
      await _loadPending();
      await widget.session.refreshTeams();
      if (!mounted) return;
      setState(() => _teamRefreshTick++);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            decision == 'approved'
                ? 'Submission approved.'
                : 'Submission returned.',
          ),
        ),
      );
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _deciding = false);
    }
  }

  Future<void> _download(PendingReviewSubmission item) async {
    if (_downloadingVersionId != null) return;
    setState(() => _downloadingVersionId = item.id);
    try {
      final bytes = await widget.session.milestoneRepository
          .downloadSubmissionFile(
            teamId: item.teamId,
            milestoneId: item.milestoneId,
            versionId: item.id,
          );
      if (!mounted) return;
      if (bytes == null) {
        throw const ApiException(message: 'The file is unavailable.');
      }
      final filename =
          item.originalFilename ?? 'submission-v${item.versionNumber}';
      final mediaType =
          PickedFileHelper.mediaTypeForExtensionOrName(filename) ??
          'application/octet-stream';
      await showGtDownloadedFileDialog(
        context: context,
        filename: filename,
        mediaType: mediaType,
        bytes: bytes,
        saveDialogTitle: 'Save submission',
      );
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open this submission.')),
        );
      }
    } finally {
      if (mounted) setState(() => _downloadingVersionId = null);
    }
  }

  Future<void> _openSubmissionsSheet({
    required String teamId,
    required String teamName,
    required String milestoneId,
    required String milestoneName,
    Milestone? milestone,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: GtColors.surfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.85,
        child: _MilestoneSubmissionsSheet(
          session: widget.session,
          teamId: teamId,
          teamName: teamName,
          milestoneId: milestoneId,
          milestoneName: milestoneName,
          milestone: milestone,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) {
        final user = widget.session.currentUser;
        final teams = widget.session.teams;
        final selected = widget.session.selectedTeam;
        return Scaffold(
          backgroundColor: GtColors.offWhite,
          appBar: AppBar(
            title: const GtWordmark(markSize: 28, fontSize: 18),
            actions: [
              IconButton(
                key: const Key('supervisor_profile_button'),
                tooltip: 'Profile',
                onPressed: _openProfile,
                icon: const Icon(Icons.account_circle_outlined),
              ),
              IconButton(
                tooltip: 'Sign out',
                onPressed: widget.session.signOut,
                icon: const Icon(Icons.logout_rounded),
              ),
            ],
          ),
          body: Stack(
            children: [
              const Positioned.fill(
                child: GtCanvasBackdrop(variant: GtCanvasVariant.home),
              ),
              RefreshIndicator(
                color: GtColors.burgundy,
                onRefresh: _refreshAll,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
                  children: [
                    Text(
                      'SUPERVISOR WORKSPACE',
                      style: GtTheme.body(
                        size: 12,
                        weight: FontWeight.w700,
                        color: GtColors.burgundy,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Hello, ${user?.firstName ?? 'Supervisor'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GtTheme.display(size: 24),
                    ),
                    if (teams.length > 1) ...[
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        key: ValueKey(
                          'supervisor_team_selector_${selected?.id}',
                        ),
                        initialValue: selected?.id,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Assigned team',
                        ),
                        items: teams
                            .map(
                              (team) => DropdownMenuItem(
                                value: team.id,
                                child: Text(
                                  team.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (id) {
                          if (id != null) widget.session.selectTeam(id);
                        },
                      ),
                    ],
                    const SizedBox(height: 12),
                    if (selected != null)
                      _SupervisorTeamPanel(
                        key: ValueKey(selected.id),
                        session: widget.session,
                        team: selected,
                        refreshTick: _teamRefreshTick,
                        onInspectMilestone: (milestone) =>
                            _openSubmissionsSheet(
                              teamId: selected.id,
                              teamName: selected.name,
                              milestoneId: milestone.id,
                              milestoneName: milestone.name,
                              milestone: milestone,
                            ),
                      )
                    else
                      const GtEmptyState(
                        artKind: GtEmptyArtKind.milestones,
                        title: 'No assigned teams',
                        message: 'Teams assigned to you will appear here.',
                      ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  'Pending submissions',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GtTheme.display(size: 20),
                                ),
                              ),
                              if (_pending.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                GtStatusChip(
                                  label: '${_pending.length}',
                                  foreground: GtColors.burgundy,
                                  background: GtColors.softBlush,
                                ),
                              ],
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Refresh reviews',
                          onPressed: _loading ? null : _loadPending,
                          icon: const Icon(Icons.refresh_rounded),
                        ),
                      ],
                    ),
                    if (_loading && _pending.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(
                          child: GtRingSpinner(
                            size: 24,
                            color: GtColors.burgundy,
                          ),
                        ),
                      ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      GtErrorBanner(message: _error!, onRetry: _loadPending),
                    ],
                    if (!_loading && _pending.isEmpty && _error == null)
                      const GtEmptyState(
                        artKind: GtEmptyArtKind.milestones,
                        title: 'Review queue clear',
                        message: 'New team submissions will appear here.',
                      ),
                    for (final item in _pending)
                      _PendingReviewCard(
                        item: item,
                        busy: _deciding || _downloadingVersionId != null,
                        downloading: _downloadingVersionId == item.id,
                        onApprove: () => _decide(item, 'approved'),
                        onReturn: () => _decide(item, 'returned'),
                        onDownload: () => _download(item),
                        onInspectHistory: () => _openSubmissionsSheet(
                          teamId: item.teamId,
                          teamName: item.teamName,
                          milestoneId: item.milestoneId,
                          milestoneName: item.milestoneName,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SupervisorTeamPanel extends StatefulWidget {
  const _SupervisorTeamPanel({
    super.key,
    required this.session,
    required this.team,
    required this.refreshTick,
    required this.onInspectMilestone,
  });

  final SessionController session;
  final Team team;
  final int refreshTick;
  final ValueChanged<Milestone> onInspectMilestone;

  @override
  State<_SupervisorTeamPanel> createState() => _SupervisorTeamPanelState();
}

class _SupervisorTeamPanelState extends State<_SupervisorTeamPanel> {
  TeamProgressSummary? _progress;
  List<Milestone> _milestones = const [];
  bool _loading = true;
  bool _creating = false;
  String? _updatingDeadlineId;
  String? _error;
  int _loadGen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _SupervisorTeamPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.team.id != widget.team.id ||
        oldWidget.refreshTick != widget.refreshTick) {
      _load();
    }
  }

  Future<void> _load() async {
    final gen = ++_loadGen;
    final teamId = widget.team.id;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<Object>([
        widget.session.progressRepository.getTeamProgress(teamId),
        widget.session.milestoneRepository.listMilestones(teamId),
      ]);
      if (!mounted || gen != _loadGen) return;
      final milestones = List<Milestone>.from(results[1] as List<Milestone>)
        ..sort((a, b) => a.dueAt.compareTo(b.dueAt));
      setState(() {
        _progress = results[0] as TeamProgressSummary;
        _milestones = milestones;
      });
    } on ApiException catch (error) {
      if (mounted && gen == _loadGen) {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted && gen == _loadGen) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _createMilestone() async {
    final form = await showDialog<(String, String, DateTime)?>(
      context: context,
      builder: (_) => const _CreateMilestoneDialog(),
    );
    if (form == null || _creating) return;
    setState(() => _creating = true);
    try {
      await widget.session.milestoneRepository.createMilestone(
        teamId: widget.team.id,
        name: form.$1,
        description: form.$2,
        dueAt: form.$3,
      );
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Milestone created.')));
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Future<void> _editDeadline(Milestone milestone) async {
    if (_updatingDeadlineId != null) return;
    final now = DateTime.now();
    final firstDate = DateTime(2000);
    final lastDate = DateTime(now.year + 10, now.month, now.day);
    final localDue = DateUtils.dateOnly(milestone.dueAt.toLocal());
    final initialDate = localDue.isBefore(firstDate)
        ? firstDate
        : (localDue.isAfter(lastDate) ? lastDate : localDue);
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: 'Update milestone deadline',
    );
    if (!mounted || picked == null) return;
    setState(() => _updatingDeadlineId = milestone.id);
    try {
      await widget.session.milestoneRepository.updateMilestoneDeadline(
        teamId: widget.team.id,
        milestoneId: milestone.id,
        dueAt: DateTime(picked.year, picked.month, picked.day, 23, 59),
      );
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Deadline updated.')));
      }
    } on ApiException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      if (mounted) {
        setState(() => _updatingDeadlineId = null);
      }
    }
  }

  String _progressSummaryText(TeamProgressSummary? progress) {
    if (progress == null) {
      return _loading ? 'Loading team progress…' : 'Progress unavailable';
    }
    if (progress.milestones.total == 0 && progress.tasks.total == 0) {
      return 'No milestones or tasks yet';
    }
    return '${progress.milestones.approved}/${progress.milestones.total} milestones · ${progress.tasks.done}/${progress.tasks.total} tasks';
  }

  String? _attentionText(TeamProgressSummary? progress) {
    if (progress == null) return null;
    final parts = <String>[];
    if (progress.milestones.overdue > 0) {
      parts.add('${progress.milestones.overdue} overdue');
    }
    if (progress.lateSubmissions > 0) {
      parts.add('${progress.lateSubmissions} late');
    }
    if (parts.isEmpty) return null;
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final progress = _progress;
    final ratio = progress?.overallRatio ?? 0.0;
    final percent = (ratio * 100).round();
    final attention = _attentionText(progress);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GtFeatureCard(
          borderRadius: GtTheme.radiusCard,
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              GtProgressRing(
                progress: ratio,
                centerLabel: '$percent%',
                subLabel: 'OVERALL',
                size: 76,
                strokeWidth: 7.5,
                labelFontSize: 20,
                countTarget: percent,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ASSIGNED TEAM',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GtTheme.body(
                        size: 11,
                        weight: FontWeight.w700,
                        color: GtColors.roseText,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      widget.team.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GtTheme.display(
                        size: 19,
                        color: GtColors.surfaceWhite,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _progressSummaryText(progress),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GtTheme.body(size: 13, color: GtColors.roseText),
                    ),
                    if (attention != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        attention,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GtTheme.body(
                          size: 12,
                          weight: FontWeight.w600,
                          color: GtColors.surfaceWhite,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Students · ${widget.team.members.length}',
                  style: GtTheme.display(size: 17),
                ),
                const SizedBox(height: 10),
                if (widget.team.members.isEmpty)
                  Text(
                    'No students assigned yet.',
                    style: GtTheme.body(size: 13, color: GtColors.mutedInk),
                  )
                else
                  for (var i = 0; i < widget.team.members.length; i++) ...[
                    if (i > 0) const SizedBox(height: 8),
                    _RosterMemberRow(member: widget.team.members[i], index: i),
                  ],
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Divider(),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Milestones · ${_milestones.length}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GtTheme.display(size: 17),
                      ),
                    ),
                    TextButton.icon(
                      key: const Key('supervisor_add_milestone_button'),
                      onPressed: _creating ? null : _createMilestone,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      icon: _creating
                          ? const GtRingSpinner(
                              size: 15,
                              color: GtColors.burgundy,
                            )
                          : const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add'),
                    ),
                  ],
                ),
                if (_loading && _milestones.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Center(
                      child: GtRingSpinner(size: 22, color: GtColors.burgundy),
                    ),
                  ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  GtErrorBanner(message: _error!, onRetry: _load),
                ],
                if (!_loading && _milestones.isEmpty && _error == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'No milestones yet. Add one to set the team schedule.',
                      style: GtTheme.body(size: 13, color: GtColors.mutedInk),
                    ),
                  ),
                for (final milestone in _milestones) ...[
                  const SizedBox(height: 10),
                  _SupervisorMilestoneTile(
                    milestone: milestone,
                    updatingDeadline: _updatingDeadlineId == milestone.id,
                    deadlineEditDisabled: _updatingDeadlineId != null,
                    onEditDeadline: () => _editDeadline(milestone),
                    onInspectSubmissions: () =>
                        widget.onInspectMilestone(milestone),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RosterMemberRow extends StatelessWidget {
  const _RosterMemberRow({required this.member, required this.index});

  final TeamMember member;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        GtInitialsAvatar(
          displayName: member.displayName,
          size: 32,
          background: GtColors.avatarColorForIndex(index),
          fontSize: 11,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            member.displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GtTheme.body(size: 14, weight: FontWeight.w600),
          ),
        ),
        const SizedBox(width: 8),
        if (member.isLeader)
          const GtStatusChip(
            label: 'Leader',
            foreground: GtColors.burgundy,
            background: GtColors.softBlush,
          )
        else
          Text(
            'Student',
            style: GtTheme.body(size: 12, color: GtColors.mutedInk),
          ),
      ],
    );
  }
}

class _SupervisorMilestoneTile extends StatelessWidget {
  const _SupervisorMilestoneTile({
    required this.milestone,
    required this.updatingDeadline,
    required this.deadlineEditDisabled,
    required this.onEditDeadline,
    required this.onInspectSubmissions,
  });

  final Milestone milestone;
  final bool updatingDeadline;
  final bool deadlineEditDisabled;
  final VoidCallback onEditDeadline;
  final VoidCallback onInspectSubmissions;

  @override
  Widget build(BuildContext context) {
    final (statusFg, statusBg, statusIcon) = switch (milestone.deadlineStatus) {
      DeadlineStatus.overdue => (
        GtColors.supportingRed,
        GtColors.errorBg,
        Icons.error_outline_rounded,
      ),
      DeadlineStatus.dueSoon => (
        GtColors.burgundy,
        GtColors.softBlush,
        Icons.schedule_rounded,
      ),
      DeadlineStatus.scheduled => (
        GtColors.mutedInk,
        GtColors.softDivider,
        Icons.event_available_outlined,
      ),
    };

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: GtColors.completedRowBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: GtColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(
                  Icons.flag_outlined,
                  size: 18,
                  color: GtColors.burgundy,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      milestone.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GtTheme.body(size: 14.5, weight: FontWeight.w700),
                    ),
                    if (milestone.description != null &&
                        milestone.description!.trim().isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        milestone.description!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GtTheme.body(
                          size: 12.5,
                          color: GtColors.mutedInk,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                key: Key('supervisor_edit_deadline_${milestone.id}'),
                tooltip: 'Edit deadline',
                visualDensity: VisualDensity.compact,
                onPressed: deadlineEditDisabled ? null : onEditDeadline,
                icon: updatingDeadline
                    ? const GtRingSpinner(size: 16, color: GtColors.burgundy)
                    : const Icon(
                        Icons.edit_calendar_outlined,
                        size: 20,
                        color: GtColors.ink,
                      ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.event_outlined,
                    size: 14,
                    color: GtColors.mutedInk,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    DateFormat('d MMM yyyy').format(milestone.dueAt.toLocal()),
                    style: GtTheme.body(size: 12.5, color: GtColors.mutedInk),
                  ),
                ],
              ),
              GtStatusChip(
                label: milestone.deadlineStatus.label,
                foreground: statusFg,
                background: statusBg,
                icon: statusIcon,
              ),
              TextButton.icon(
                key: Key('supervisor_milestone_submissions_${milestone.id}'),
                onPressed: onInspectSubmissions,
                style: TextButton.styleFrom(
                  foregroundColor: GtColors.statusNavy,
                  backgroundColor: GtColors.statusBlueBg,
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(99),
                  ),
                  textStyle: GtTheme.body(size: 12, weight: FontWeight.w700),
                ),
                icon: const Icon(Icons.history_rounded, size: 15),
                label: const Text('Submissions'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PendingReviewCard extends StatelessWidget {
  const _PendingReviewCard({
    required this.item,
    required this.busy,
    required this.downloading,
    required this.onApprove,
    required this.onReturn,
    required this.onDownload,
    required this.onInspectHistory,
  });

  final PendingReviewSubmission item;
  final bool busy;
  final bool downloading;
  final VoidCallback onApprove;
  final VoidCallback onReturn;
  final VoidCallback onDownload;
  final VoidCallback onInspectHistory;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(top: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    '${item.teamName} · ${item.milestoneName}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GtTheme.body(size: 15, weight: FontWeight.w700),
                  ),
                ),
                if (item.isLate) ...[
                  const SizedBox(width: 8),
                  const GtLateBadge(),
                ],
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'v${item.versionNumber} · ${item.submitterName} · ${DateFormat('d MMM · HH:mm').format(item.submittedAt.toLocal())}',
              style: GtTheme.body(size: 12.5, color: GtColors.mutedInk),
            ),
            const SizedBox(height: 10),
            if (item.sourceType == 'link' && item.url != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: GtColors.completedRowBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: GtColors.cardBorder),
                ),
                child: SelectableText(
                  item.url!,
                  style: GtTheme.body(
                    size: 13,
                    weight: FontWeight.w600,
                    color: GtColors.statusNavy,
                  ),
                ),
              )
            else
              OutlinedButton.icon(
                key: Key('pending_download_${item.id}'),
                onPressed: busy ? null : onDownload,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                icon: downloading
                    ? const GtRingSpinner(size: 16, color: GtColors.burgundy)
                    : const Icon(Icons.download_outlined, size: 18),
                label: Text(
                  item.originalFilename ?? 'Download submission',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            const SizedBox(height: 8),
            TextButton.icon(
              key: Key('pending_history_${item.id}'),
              onPressed: onInspectHistory,
              style: TextButton.styleFrom(
                foregroundColor: GtColors.statusNavy,
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
              icon: const Icon(Icons.history_rounded, size: 17),
              label: Text(
                item.versionNumber > 1
                    ? 'Prior versions (v1–v${item.versionNumber - 1})'
                    : 'Version history',
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  key: Key('pending_return_${item.id}'),
                  onPressed: busy ? null : onReturn,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),
                  child: const Text('Return with feedback'),
                ),
                FilledButton(
                  key: Key('pending_approve_${item.id}'),
                  onPressed: busy ? null : onApprove,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  child: const Text('Approve'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _VersionWithReview {
  const _VersionWithReview({
    required this.version,
    this.review,
    this.reviewError,
  });

  final SubmissionVersion version;
  final SupervisorReview? review;
  final String? reviewError;
}

class _MilestoneSubmissionsSheet extends StatefulWidget {
  const _MilestoneSubmissionsSheet({
    required this.session,
    required this.teamId,
    required this.teamName,
    required this.milestoneId,
    required this.milestoneName,
    this.milestone,
  });

  final SessionController session;
  final String teamId;
  final String teamName;
  final String milestoneId;
  final String milestoneName;
  final Milestone? milestone;

  @override
  State<_MilestoneSubmissionsSheet> createState() =>
      _MilestoneSubmissionsSheetState();
}

class _MilestoneSubmissionsSheetState
    extends State<_MilestoneSubmissionsSheet> {
  List<_VersionWithReview> _entries = const [];
  bool _loading = true;
  String? _error;
  String? _downloadingVersionId;
  String? _downloadError;
  int _loadGen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final gen = ++_loadGen;
    setState(() {
      _loading = true;
      _error = null;
      _downloadError = null;
    });
    try {
      final versions = await widget.session.milestoneRepository.listSubmissions(
        teamId: widget.teamId,
        milestoneId: widget.milestoneId,
      );
      if (!mounted || gen != _loadGen) return;

      final entries = await Future.wait<_VersionWithReview>(
        versions.reversed.map((version) async {
          final hasDecision =
              version.reviewStatus == ReviewStatus.returned ||
              version.reviewStatus == ReviewStatus.approved;
          if (!hasDecision) {
            return _VersionWithReview(version: version);
          }
          try {
            final review = await widget.session.milestoneRepository.getReview(
              teamId: widget.teamId,
              milestoneId: widget.milestoneId,
              versionId: version.id,
            );
            return _VersionWithReview(version: version, review: review);
          } on ApiException catch (error) {
            return _VersionWithReview(
              version: version,
              reviewError: error.message,
            );
          }
        }),
      );
      if (!mounted || gen != _loadGen) return;
      setState(() => _entries = entries);
    } on ApiException catch (error) {
      if (mounted && gen == _loadGen) {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted && gen == _loadGen) {
        setState(() => _loading = false);
      }
    }
  }

  String _submitterName(String userId) {
    for (final team in widget.session.teams) {
      if (team.id == widget.teamId) {
        final member = team.memberById(userId);
        if (member != null) return member.displayName;
      }
    }
    return 'Team student';
  }

  Future<void> _downloadVersion(SubmissionVersion version) async {
    if (version.sourceType != 'file' || _downloadingVersionId != null) return;
    setState(() {
      _downloadingVersionId = version.id;
      _downloadError = null;
    });
    try {
      final bytes = await widget.session.milestoneRepository
          .downloadSubmissionFile(
            teamId: widget.teamId,
            milestoneId: widget.milestoneId,
            versionId: version.id,
          );
      if (!mounted) return;
      if (bytes == null) {
        setState(() {
          _downloadError = 'Submission file could not be found on the server.';
        });
        return;
      }
      final filename =
          version.originalFilename ?? 'submission-v${version.versionNumber}';
      final mediaType =
          version.mediaType ??
          PickedFileHelper.mediaTypeForExtensionOrName(filename) ??
          'application/octet-stream';
      await showGtDownloadedFileDialog(
        context: context,
        filename: filename,
        mediaType: mediaType,
        bytes: bytes,
        saveDialogTitle: 'Save submission copy',
      );
    } on ApiException catch (error) {
      if (mounted) setState(() => _downloadError = error.message);
    } finally {
      if (mounted) setState(() => _downloadingVersionId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final milestone = widget.milestone;
    return SafeArea(
      top: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 10),
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: GtColors.mutedBorder,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 8, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'SUBMISSION HISTORY',
                        style: GtTheme.body(
                          size: 11,
                          weight: FontWeight.w700,
                          color: GtColors.burgundy,
                          letterSpacing: 1.1,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        widget.milestoneName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GtTheme.display(size: 20),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        milestone != null
                            ? '${widget.teamName} · Due ${DateFormat('d MMM yyyy').format(milestone.dueAt.toLocal())}'
                            : widget.teamName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GtTheme.body(size: 13, color: GtColors.mutedInk),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh history',
                  onPressed: _loading ? null : _load,
                  icon: const Icon(Icons.refresh_rounded),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: _loading
                ? const GtLoadingState(message: 'Loading submission history…')
                : _error != null
                ? GtErrorState(
                    title: 'Could not load submissions',
                    message: _error!,
                    onRetry: _load,
                  )
                : _entries.isEmpty
                ? const GtEmptyState(
                    artKind: GtEmptyArtKind.milestones,
                    title: 'No submissions yet',
                    message: 'Submitted files and links for this milestone will appear here.',
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
                    itemCount:
                        _entries.length + (_downloadError != null ? 1 : 0),
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      if (_downloadError != null && index == 0) {
                        return GtErrorBanner(message: _downloadError!);
                      }
                      final entry =
                          _entries[index - (_downloadError != null ? 1 : 0)];
                      final v = entry.version;
                      return _SubmissionHistoryCard(
                        entry: entry,
                        submitterName: _submitterName(v.submittedBy),
                        isDownloading: _downloadingVersionId == v.id,
                        downloadDisabled: _downloadingVersionId != null,
                        onDownload: v.sourceType == 'file'
                            ? () => _downloadVersion(v)
                            : null,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _SubmissionHistoryCard extends StatelessWidget {
  const _SubmissionHistoryCard({
    required this.entry,
    required this.submitterName,
    required this.isDownloading,
    required this.downloadDisabled,
    this.onDownload,
  });

  final _VersionWithReview entry;
  final String submitterName;
  final bool isDownloading;
  final bool downloadDisabled;
  final VoidCallback? onDownload;

  @override
  Widget build(BuildContext context) {
    final v = entry.version;
    final review = entry.review;
    final sizeLabel = v.fileSizeBytes != null
        ? ' · ${PickedFileHelper.formatByteSize(v.fileSizeBytes!)}'
        : '';

    final (statusFg, statusBg, statusIcon) = switch (v.reviewStatus) {
      ReviewStatus.approved => (
        GtColors.statusNavyDeep,
        GtColors.statusBlueBg,
        Icons.verified_outlined,
      ),
      ReviewStatus.returned => (
        GtColors.supportingRed,
        GtColors.errorBg,
        Icons.feedback_outlined,
      ),
      ReviewStatus.pendingReview => (
        GtColors.statusCobalt,
        GtColors.statusBlueBg,
        Icons.hourglass_top_rounded,
      ),
      ReviewStatus.notSubmitted => (
        GtColors.mutedInk,
        GtColors.softDivider,
        Icons.radio_button_unchecked_rounded,
      ),
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: GtColors.completedRowBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: GtColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              GtStatusChip(
                label: 'v${v.versionNumber}',
                foreground: GtColors.burgundy,
                background: GtColors.softBlush,
                icon: Icons.layers_outlined,
              ),
              if (v.isLate)
                const GtLateBadge()
              else
                const GtStatusChip(
                  label: 'On time',
                  foreground: GtColors.statusNavyDeep,
                  background: GtColors.statusBlueBg,
                  icon: Icons.check_circle_outline_rounded,
                ),
              GtStatusChip(
                label: v.reviewStatus.label,
                foreground: statusFg,
                background: statusBg,
                icon: statusIcon,
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (v.sourceType == 'link' && v.url != null)
            SelectableText(
              v.url!,
              style: GtTheme.body(
                size: 13.5,
                weight: FontWeight.w600,
                color: GtColors.statusNavy,
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${v.displaySource}$sizeLabel',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GtTheme.body(size: 14, weight: FontWeight.w600),
                  ),
                ),
                if (onDownload != null)
                  IconButton(
                    key: Key('history_download_${v.id}'),
                    tooltip: 'Download file',
                    onPressed: downloadDisabled ? null : onDownload,
                    icon: isDownloading
                        ? const GtRingSpinner(
                            size: 18,
                            color: GtColors.burgundy,
                          )
                        : const Icon(
                            Icons.download_rounded,
                            color: GtColors.burgundy,
                          ),
                  ),
              ],
            ),
          const SizedBox(height: 4),
          Text(
            '$submitterName · ${DateFormat('d MMM yyyy · HH:mm').format(v.submittedAt.toLocal())} · ${v.receiptCode}',
            style: GtTheme.body(
              size: 12,
              color: GtColors.mutedInk,
              tabular: true,
            ),
          ),
          if (review != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: review.decision == ReviewStatus.returned
                    ? GtColors.errorBg
                    : GtColors.statusBlueBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color:
                      (review.decision == ReviewStatus.returned
                              ? GtColors.supportingRed
                              : GtColors.statusNavy)
                          .withValues(alpha: 0.22),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    review.decision == ReviewStatus.returned
                        ? 'RETURNED · SUPERVISOR FEEDBACK'
                        : 'APPROVED · SUPERVISOR REVIEW',
                    style: GtTheme.body(
                      size: 11,
                      weight: FontWeight.w700,
                      color: review.decision == ReviewStatus.returned
                          ? GtColors.supportingRed
                          : GtColors.statusNavy,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    review.feedback != null &&
                            review.feedback!.trim().isNotEmpty
                        ? review.feedback!
                        : 'No written feedback provided.',
                    style: GtTheme.body(size: 13.5, height: 1.4),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Reviewed ${DateFormat('d MMM yyyy · HH:mm').format(review.reviewedAt.toLocal())}',
                    style: GtTheme.body(size: 11.5, color: GtColors.mutedInk),
                  ),
                ],
              ),
            ),
          ] else if (entry.reviewError != null) ...[
            const SizedBox(height: 8),
            Text(
              entry.reviewError!,
              style: GtTheme.body(size: 12.5, color: GtColors.supportingRed),
            ),
          ] else if (v.reviewStatus == ReviewStatus.returned ||
              v.reviewStatus == ReviewStatus.approved) ...[
            const SizedBox(height: 8),
            Text(
              'Review details unavailable.',
              style: GtTheme.body(size: 12.5, color: GtColors.mutedInk),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReturnFeedbackDialog extends StatefulWidget {
  const _ReturnFeedbackDialog({required this.item});

  final PendingReviewSubmission item;

  @override
  State<_ReturnFeedbackDialog> createState() => _ReturnFeedbackDialogState();
}

class _ReturnFeedbackDialogState extends State<_ReturnFeedbackDialog> {
  final _feedbackController = TextEditingController();
  String? _validationError;

  @override
  void dispose() {
    _feedbackController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: GtColors.surfaceWhite,
      title: Text('Return for changes', style: GtTheme.display(size: 18)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${widget.item.teamName} · ${widget.item.milestoneName} (v${widget.item.versionNumber})',
              style: GtTheme.body(size: 13, color: GtColors.mutedInk),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('supervisor_return_feedback_field'),
              controller: _feedbackController,
              minLines: 2,
              maxLines: 5,
              maxLength: 2000,
              decoration: InputDecoration(
                labelText: 'Feedback',
                hintText: 'Explain what should be revised…',
                errorText: _validationError,
              ),
              onChanged: (_) {
                if (_validationError != null) {
                  setState(() => _validationError = null);
                }
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('supervisor_confirm_return_button'),
          onPressed: () {
            final trimmed = _feedbackController.text.trim();
            if (trimmed.isEmpty) {
              setState(
                () => _validationError = 'Enter feedback before returning.',
              );
              return;
            }
            Navigator.pop(context, trimmed);
          },
          child: const Text('Return'),
        ),
      ],
    );
  }
}

class _CreateMilestoneDialog extends StatefulWidget {
  const _CreateMilestoneDialog();

  @override
  State<_CreateMilestoneDialog> createState() => _CreateMilestoneDialogState();
}

class _CreateMilestoneDialogState extends State<_CreateMilestoneDialog> {
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  DateTime? _dueAt;
  String? _validationError;

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    return AlertDialog(
      backgroundColor: GtColors.surfaceWhite,
      title: Text('New milestone', style: GtTheme.display(size: 18)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('supervisor_milestone_name_field'),
              controller: _nameController,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Milestone name'),
              onChanged: (_) {
                if (_validationError != null) {
                  setState(() => _validationError = null);
                }
              },
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('supervisor_milestone_description_field'),
              controller: _descriptionController,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('supervisor_milestone_deadline_picker'),
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _dueAt ?? today.add(const Duration(days: 7)),
                  firstDate: today,
                  lastDate: today.add(const Duration(days: 3650)),
                );
                if (picked != null && mounted) {
                  setState(() {
                    _dueAt = DateTime(
                      picked.year,
                      picked.month,
                      picked.day,
                      23,
                      59,
                    );
                    _validationError = null;
                  });
                }
              },
              icon: const Icon(Icons.calendar_month_outlined, size: 18),
              label: Text(
                _dueAt == null
                    ? 'Choose deadline'
                    : DateFormat.yMMMd().format(_dueAt!),
              ),
            ),
            if (_validationError != null) ...[
              const SizedBox(height: 8),
              Text(
                _validationError!,
                style: GtTheme.body(
                  size: 12.5,
                  weight: FontWeight.w600,
                  color: GtColors.supportingRed,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('supervisor_create_milestone_confirm'),
          onPressed: () {
            final trimmedName = _nameController.text.trim();
            if (trimmedName.isEmpty) {
              setState(() => _validationError = 'Enter a milestone name.');
              return;
            }
            if (_dueAt == null) {
              setState(() => _validationError = 'Choose a deadline date.');
              return;
            }
            Navigator.pop(context, (
              trimmedName,
              _descriptionController.text.trim(),
              _dueAt!,
            ));
          },
          child: const Text('Create'),
        ),
      ],
    );
  }
}
