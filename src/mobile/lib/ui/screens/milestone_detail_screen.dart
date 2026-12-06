import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/motion/gt_motion.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/milestone_models.dart';
import '../../data/models/submission_models.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../widgets/gt_animations.dart';
import '../widgets/gt_illustrations.dart';
import '../widgets/gt_logo.dart';
import '../widgets/gt_stage_track.dart';
import '../widgets/gt_states.dart';
import 'submission_sent_screen.dart';

/// Milestone detail, version history, supervisor review feedback,
/// S+11 Milestone Approved seal view, and File / HTTPS Link submission flow.
class MilestoneDetailScreen extends StatefulWidget {
  const MilestoneDetailScreen({
    super.key,
    required this.session,
    required this.workspace,
    required this.milestoneId,
  });

  final SessionController session;
  final WorkspaceController workspace;
  final String milestoneId;

  @override
  State<MilestoneDetailScreen> createState() => _MilestoneDetailScreenState();
}

class _MilestoneDetailScreenState extends State<MilestoneDetailScreen> {
  static const int _maxFileBytes = 20 * 1024 * 1024;
  static const Set<String> _allowedExtensions = <String>{
    'pdf',
    'docx',
    'pptx',
    'png',
    'jpg',
    'jpeg',
    'zip',
    'txt',
  };

  bool _useLinkMode = false;
  final _linkController = TextEditingController();
  String? _selectedFileName;
  Uint8List? _selectedFileBytes;
  bool _isSubmitting = false;
  String? _submitError;
  int _shakeTrigger = 0;
  int _approvedReplayKey = 0;

  @override
  void dispose() {
    _linkController.dispose();
    super.dispose();
  }

  Milestone? _findMilestone() {
    for (final m in widget.workspace.milestones) {
      if (m.id == widget.milestoneId) return m;
    }
    return null;
  }

  Future<void> _pickFile() async {
    setState(() => _submitError = null);
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: _allowedExtensions.toList(),
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final picked = result.files.first;
    final ext = picked.extension?.toLowerCase() ?? '';
    if (!_allowedExtensions.contains(ext)) {
      setState(() {
        _submitError = 'Unsupported file type. Allowed: .pdf, .docx, .pptx, .png, .jpg, .jpeg, .zip, .txt.';
        _shakeTrigger++;
      });
      return;
    }
    final bytes = picked.bytes;
    if (bytes == null || bytes.isEmpty) {
      setState(() {
        _submitError = 'Selected file is empty or unreadable.';
        _shakeTrigger++;
      });
      return;
    }
    if (bytes.length > _maxFileBytes) {
      setState(() {
        _submitError = 'File exceeds the 20 MiB backend limit.';
        _shakeTrigger++;
      });
      return;
    }
    setState(() {
      _selectedFileName = picked.name;
      _selectedFileBytes = bytes;
    });
  }

  Future<void> _submitDeliverable(Milestone milestone, bool isRevision) async {
    setState(() => _submitError = null);

    if (_useLinkMode) {
      final rawUrl = _linkController.text.trim();
      final uri = Uri.tryParse(rawUrl);
      if (rawUrl.isEmpty ||
          uri == null ||
          uri.scheme.toLowerCase() != 'https' ||
          uri.host.isEmpty) {
        setState(() {
          _submitError = 'Enter a valid https:// submission URL.';
          _shakeTrigger++;
        });
        return;
      }
      if (rawUrl.length > 2048) {
        setState(() {
          _submitError = 'URL must be 2048 characters or fewer.';
          _shakeTrigger++;
        });
        return;
      }
    } else if (_selectedFileName == null || _selectedFileBytes == null) {
      setState(() {
        _submitError = 'Choose a file to upload first.';
        _shakeTrigger++;
      });
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final SubmissionVersion created;
      if (_useLinkMode) {
        created = await widget.workspace.submitLink(
          milestoneId: milestone.id,
          url: _linkController.text.trim(),
          isRevision: isRevision,
        );
      } else {
        created = await widget.workspace.submitFile(
          milestoneId: milestone.id,
          filename: _selectedFileName!,
          bytes: _selectedFileBytes!,
          isRevision: isRevision,
        );
      }

      if (!mounted) return;
      _linkController.clear();
      setState(() {
        _selectedFileName = null;
        _selectedFileBytes = null;
      });
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SubmissionSentScreen(
            milestoneName: milestone.name,
            version: created,
            hasSupervisorAssigned:
                widget.session.selectedTeam?.supervisorId != null,
          ),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitError = e.message;
        _shakeTrigger++;
      });
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.session, widget.workspace]),
      builder: (context, _) {
        final milestone = _findMilestone();
        if (milestone == null) {
          return Scaffold(
            backgroundColor: GtColors.offWhite,
            appBar: AppBar(title: const Text('Milestone')),
            body: const GtEmptyState(
              title: 'Milestone not found',
              message: 'It may belong to another team or was removed.',
            ),
          );
        }

        final versions =
            widget.workspace.submissionsByMilestone[milestone.id] ?? const [];
        final latest = versions.isNotEmpty ? versions.last : null;
        final review = widget.workspace.latestReviewsByMilestone[milestone.id];
        final reviewStatus = latest?.reviewStatus ?? ReviewStatus.notSubmitted;

        if (reviewStatus == ReviewStatus.approved && latest != null) {
          return _buildApprovedView(
            context,
            milestone: milestone,
            versions: versions,
            latest: latest,
            review: review,
          );
        }

        return _buildStandardView(
          context,
          milestone: milestone,
          versions: versions,
          latest: latest,
          review: review,
          reviewStatus: reviewStatus,
        );
      },
    );
  }

  /// S+11 Milestone Approved view (`m_approved.dc.html`).
  Widget _buildApprovedView(
    BuildContext context, {
    required Milestone milestone,
    required List<SubmissionVersion> versions,
    required SubmissionVersion latest,
    required SupervisorReview? review,
  }) {
    final progress = widget.workspace.progress;
    final approvedCount = progress?.milestones.approved ?? 1;
    final totalCount =
        progress?.milestones.total ?? widget.workspace.milestones.length;
    final submitterName = widget.workspace.memberName(latest.submittedBy);
    final milestones = widget.workspace.milestones;
    var assignedNext = false;
    final nodes = milestones.take(9).map((m) {
      final done =
          widget.workspace.reviewStatusFor(m.id) == ReviewStatus.approved;
      var current = false;
      if (!done && !assignedNext) {
        current = true;
        assignedNext = true;
      }
      return GtTrackNode(label: m.name, isCompleted: done, isCurrent: current);
    }).toList();

    return Scaffold(
      backgroundColor: GtColors.offWhite,
      body: RefreshIndicator(
        onRefresh: () => widget.workspace.refreshMilestone(milestone.id),
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            Container(
              decoration: const BoxDecoration(
                color: GtColors.statusNavy,
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(32),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              child: SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(
                            Icons.chevron_left_rounded,
                            color: GtColors.surfaceWhite,
                            size: 28,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            'Milestone · ${milestone.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GtTheme.body(
                              size: 14,
                              color: GtColors.statusSoftBlue,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    KeyedSubtree(
                      key: ValueKey<int>(_approvedReplayKey),
                      child: const ApprovedSealStamp(),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'MILESTONE APPROVED',
                      style: GtTheme.body(
                        size: 12,
                        weight: FontWeight.w700,
                        color: GtColors.statusSoftBlue,
                        letterSpacing: 1.5,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      milestone.name,
                      textAlign: TextAlign.center,
                      style: GtTheme.display(
                        size: 26,
                        color: GtColors.surfaceWhite,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      review != null
                          ? 'Approved by assigned supervisor · ${DateFormat('d MMM yyyy').format(review.reviewedAt.toLocal())}'
                          : 'Approved by assigned supervisor',
                      textAlign: TextAlign.center,
                      style: GtTheme.body(
                        size: 13,
                        color: GtColors.statusSoftBlue,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: GtColors.surfaceWhite,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: GtColors.cardBorder),
                    ),
                    child: Column(
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text(
                              'PROJECT PROGRESS',
                              style: GtTheme.body(
                                size: 11,
                                weight: FontWeight.w700,
                                color: GtColors.mutedInk,
                                letterSpacing: 1.2,
                              ),
                            ),
                            RichText(
                              text: TextSpan(
                                style: GtTheme.body(
                                  size: 14,
                                  weight: FontWeight.w600,
                                ),
                                children: [
                                  TextSpan(
                                    text: '$approvedCount',
                                    style: GtTheme.display(
                                      size: 17,
                                      color: GtColors.burgundy,
                                      tabular: true,
                                    ),
                                  ),
                                  TextSpan(
                                    text: ' of $totalCount milestones approved',
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        GtStageTrack(nodes: nodes, onDark: false),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: GtColors.surfaceWhite,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: GtColors.cardBorder),
                    ),
                    child: Column(
                      children: [
                        _DetailRow(
                          label: 'Submitted by',
                          child: Row(
                            children: [
                              GtInitialsAvatar(
                                displayName: submitterName,
                                size: 24,
                                background: GtColors.statusNavy,
                                fontSize: 10,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  submitterName,
                                  style: GtTheme.body(
                                    size: 14,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Divider(),
                        _DetailRow(
                          label: 'Latest version',
                          child: Text(
                            'v${latest.versionNumber} · ${DateFormat('d MMM · HH:mm').format(latest.submittedAt.toLocal())}',
                            style: GtTheme.body(
                              size: 14,
                              weight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Divider(),
                        _DetailRow(
                          label: 'Timing',
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: latest.isLate
                                ? const GtLateBadge()
                                : const GtStatusChip(
                                    label: 'On time',
                                    foreground: GtColors.statusNavyDeep,
                                    background: GtColors.statusBlueBg,
                                    icon: Icons.check_circle_outline_rounded,
                                  ),
                          ),
                        ),
                        if (review?.feedback != null &&
                            review!.feedback!.trim().isNotEmpty) ...[
                          const Divider(),
                          _DetailRow(
                            label: 'Feedback',
                            child: Text(
                              review.feedback!,
                              style: GtTheme.body(size: 14),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Back to project'),
                    ),
                  ),
                  if (!GtMotion.reduceMotion(context))
                    TextButton(
                      onPressed: () => setState(() => _approvedReplayKey++),
                      style: TextButton.styleFrom(
                        foregroundColor: GtColors.mutedInk,
                      ),
                      child: const Text('Replay'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStandardView(
    BuildContext context, {
    required Milestone milestone,
    required List<SubmissionVersion> versions,
    required SubmissionVersion? latest,
    required SupervisorReview? review,
    required ReviewStatus reviewStatus,
  }) {
    final user = widget.session.currentUser;
    final canSubmit =
        (user?.isStudent ?? false) &&
        widget.session.isCurrentUserTeamMember &&
        (reviewStatus == ReviewStatus.notSubmitted ||
            reviewStatus == ReviewStatus.returned);
    final isRevision = reviewStatus == ReviewStatus.returned;

    return Scaffold(
      backgroundColor: GtColors.offWhite,
      appBar: AppBar(title: const Text('Milestone')),
      body: RefreshIndicator(
        color: GtColors.burgundy,
        onRefresh: () => widget.workspace.refreshMilestone(milestone.id),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: GtColors.surfaceWhite,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: GtColors.cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      GtStatusChip(
                        label: reviewStatus.label,
                        foreground: reviewStatus == ReviewStatus.returned
                            ? GtColors.supportingRed
                            : reviewStatus == ReviewStatus.pendingReview
                            ? GtColors.statusCobalt
                            : GtColors.burgundy,
                        background: reviewStatus == ReviewStatus.returned
                            ? GtColors.errorBg
                            : reviewStatus == ReviewStatus.pendingReview
                            ? GtColors.statusBlueBg
                            : GtColors.softBlush,
                        icon: switch (reviewStatus) {
                          ReviewStatus.notSubmitted =>
                            Icons.radio_button_unchecked_rounded,
                          ReviewStatus.pendingReview =>
                            Icons.hourglass_top_rounded,
                          ReviewStatus.returned => Icons.feedback_outlined,
                          ReviewStatus.approved => Icons.verified_outlined,
                        },
                      ),
                      GtStatusChip(
                        label: milestone.deadlineStatus.label,
                        foreground:
                            milestone.deadlineStatus == DeadlineStatus.overdue
                            ? GtColors.supportingRed
                            : GtColors.mutedInk,
                        background:
                            milestone.deadlineStatus == DeadlineStatus.overdue
                            ? GtColors.errorBg
                            : GtColors.softDivider,
                        icon: milestone.deadlineStatus == DeadlineStatus.overdue
                            ? Icons.error_outline_rounded
                            : Icons.schedule_rounded,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(milestone.name, style: GtTheme.display(size: 22)),
                  if (milestone.description != null &&
                      milestone.description!.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      milestone.description!,
                      style: GtTheme.body(size: 14, color: GtColors.mutedInk),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(
                        Icons.event_outlined,
                        size: 16,
                        color: GtColors.mutedInk,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Deadline ${DateFormat('EEE d MMM yyyy · HH:mm').format(milestone.dueAt.toLocal())}',
                          style: GtTheme.body(
                            size: 13,
                            color: GtColors.mutedInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (review != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: review.decision == ReviewStatus.returned
                      ? GtColors.errorBg
                      : GtColors.statusBlueBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color:
                        (review.decision == ReviewStatus.returned
                                ? GtColors.supportingRed
                                : GtColors.statusNavy)
                            .withValues(alpha: 0.25),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      review.decision == ReviewStatus.returned
                          ? 'SUPERVISOR FEEDBACK · CHANGES REQUESTED'
                          : 'SUPERVISOR FEEDBACK',
                      style: GtTheme.body(
                        size: 11,
                        weight: FontWeight.w700,
                        color: review.decision == ReviewStatus.returned
                            ? GtColors.supportingRed
                            : GtColors.statusNavy,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      review.feedback ?? 'No written feedback provided.',
                      style: GtTheme.body(size: 14, height: 1.45),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Reviewed ${DateFormat('d MMM yyyy · HH:mm').format(review.reviewedAt.toLocal())}',
                      style: GtTheme.body(size: 12, color: GtColors.mutedInk),
                    ),
                  ],
                ),
              ),
            ],
            if (canSubmit) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: GtColors.surfaceWhite,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: GtColors.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      isRevision
                          ? 'Submit revised version (v${versions.length + 1})'
                          : 'Submit milestone deliverable',
                      style: GtTheme.display(size: 18),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      milestone.deadlineStatus == DeadlineStatus.overdue
                          ? 'Note: submitting after the deadline will be flagged Late by the backend.'
                          : 'Upload a file (up to 20 MiB) or submit an HTTPS link.',
                      style: GtTheme.body(
                        size: 13,
                        color:
                            milestone.deadlineStatus == DeadlineStatus.overdue
                            ? GtColors.supportingRed
                            : GtColors.mutedInk,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: GtColors.softDivider,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _ModeTab(
                              label: 'Upload file',
                              selected: !_useLinkMode,
                              onTap: () => setState(() {
                                _useLinkMode = false;
                                _submitError = null;
                              }),
                            ),
                          ),
                          Expanded(
                            child: _ModeTab(
                              label: 'HTTPS link',
                              selected: _useLinkMode,
                              onTap: () => setState(() {
                                _useLinkMode = true;
                                _submitError = null;
                              }),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_submitError != null) ...[
                      GtShakeError(
                        shakeTrigger: _shakeTrigger,
                        child: GtErrorBanner(message: _submitError!),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_useLinkMode)
                      GtShakeError(
                        shakeTrigger: _shakeTrigger,
                        child: TextField(
                          key: const Key('submission_link_field'),
                          controller: _linkController,
                          keyboardType: TextInputType.url,
                          decoration: const InputDecoration(
                            labelText: 'HTTPS URL',
                            hintText: 'https://example.org/submissions/srs-v1',
                          ),
                        ),
                      )
                    else
                      OutlinedButton.icon(
                        key: const Key('submission_pick_file_button'),
                        onPressed: _isSubmitting ? null : _pickFile,
                        icon: const Icon(Icons.attach_file_rounded, size: 18),
                        label: Text(
                          _selectedFileName ?? 'Choose .pdf, .docx, .pptx, .png, .jpg, .zip, .txt',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        key: const Key('submission_submit_button'),
                        onPressed: _isSubmitting
                            ? null
                            : () => _submitDeliverable(milestone, isRevision),
                        child: _isSubmitting
                            ? const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  GtRingSpinner(
                                    size: 20,
                                    color: GtColors.surfaceWhite,
                                  ),
                                  SizedBox(width: 10),
                                  Text('Uploading submission…'),
                                ],
                              )
                            : Text(
                                isRevision
                                    ? 'Submit v${versions.length + 1}'
                                    : 'Submit milestone',
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (reviewStatus == ReviewStatus.pendingReview &&
                latest != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: GtColors.statusBlueBg,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  'Version v${latest.versionNumber} is currently pending supervisor review and cannot be replaced until reviewed.',
                  style: GtTheme.body(
                    size: 13,
                    weight: FontWeight.w600,
                    color: GtColors.statusNavy,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 18),
            Text(
              'SUBMISSION HISTORY',
              style: GtTheme.body(
                size: 12,
                weight: FontWeight.w700,
                color: GtColors.mutedInk,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 10),
            if (versions.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: GtColors.surfaceWhite,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: GtColors.cardBorder),
                ),
                child: Text(
                  'No versions submitted yet.',
                  style: GtTheme.body(size: 14, color: GtColors.mutedInk),
                ),
              )
            else
              ...versions.reversed.map(
                (v) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _VersionTile(
                    version: v,
                    submitterName: widget.workspace.memberName(v.submittedBy),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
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
                    blurRadius: 4,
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
    );
  }
}

class _VersionTile extends StatelessWidget {
  const _VersionTile({required this.version, required this.submitterName});

  final SubmissionVersion version;
  final String submitterName;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: GtColors.surfaceWhite,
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
                label: 'v${version.versionNumber}',
                foreground: GtColors.burgundy,
                background: GtColors.softBlush,
                icon: Icons.layers_outlined,
              ),
              if (version.isLate)
                const GtLateBadge()
              else
                const GtStatusChip(
                  label: 'On time',
                  foreground: GtColors.statusNavyDeep,
                  background: GtColors.statusBlueBg,
                  icon: Icons.check_circle_outline_rounded,
                ),
              Text(
                version.reviewStatus.label,
                style: GtTheme.body(
                  size: 12,
                  weight: FontWeight.w700,
                  color: GtColors.mutedInk,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            version.displaySource,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GtTheme.body(size: 14, weight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            'Submitted by $submitterName · ${DateFormat('d MMM · HH:mm').format(version.submittedAt.toLocal())}',
            style: GtTheme.body(size: 12, color: GtColors.mutedInk),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: GtTheme.body(size: 14, color: GtColors.mutedInk),
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}
