import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/motion/gt_motion.dart';
import '../../core/network/api_error.dart';
import '../../core/storage/picked_file_helper.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/milestone_models.dart';
import '../../data/models/submission_models.dart';
import '../../data/models/task_models.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../widgets/gt_animations.dart';
import '../widgets/gt_illustrations.dart';
import '../widgets/gt_logo.dart';
import '../widgets/gt_stage_track.dart';
import '../widgets/gt_states.dart';
import 'submission_sent_screen.dart';
import 'task_detail_sheet.dart';

/// Milestone detail, version history, supervisor review feedback,
/// S+11 Milestone Approved seal view, and File / HTTPS Link submission flow.
class MilestoneDetailScreen extends StatefulWidget {
  const MilestoneDetailScreen({
    super.key,
    required this.session,
    required this.workspace,
    required this.milestoneId,
    @visibleForTesting this.testPlatformOverride,
  });

  final SessionController session;
  final WorkspaceController workspace;
  final String milestoneId;
  final TargetPlatform? testPlatformOverride;

  @override
  State<MilestoneDetailScreen> createState() => _MilestoneDetailScreenState();
}

class _MilestoneDetailScreenState extends State<MilestoneDetailScreen> {
  bool _useLinkMode = false;
  final _linkController = TextEditingController();
  String? _selectedFileName;
  String? _selectedFileMediaType;
  Uint8List? _selectedFileBytes;
  bool _isPickingFile = false;
  bool _isSubmitting = false;
  String? _downloadingVersionId;
  String? _submitError;
  String? _downloadError;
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
    if (_isPickingFile || _isSubmitting) return;
    setState(() {
      _isPickingFile = true;
      _submitError = null;
    });
    try {
      final outcome = await PickedFileHelper.pickBoundedFile(
        testPlatformOverride: widget.testPlatformOverride,
      );
      if (!mounted) return;
      if (outcome.cancelled) return;
      if (outcome.pickerFailed) {
        setState(() {
          _submitError = 'Unable to open file picker on this device.';
          _shakeTrigger++;
        });
        return;
      }
      if (outcome.invalidType) {
        setState(() {
          _submitError = 'Unsupported file type. Allowed: .pdf, .docx, .pptx, .png, .jpg, .jpeg, .zip, .txt.';
          _shakeTrigger++;
        });
        return;
      }
      if (outcome.tooLarge) {
        setState(() {
          _submitError = 'File exceeds the 20 MiB backend limit.';
          _shakeTrigger++;
        });
        return;
      }
      if (outcome.unreadable || !outcome.hasFile) {
        setState(() {
          _submitError = 'Selected file is empty or unreadable.';
          _shakeTrigger++;
        });
        return;
      }
      setState(() {
        _selectedFileName = outcome.filename;
        _selectedFileMediaType = outcome.mediaType;
        _selectedFileBytes = outcome.bytes;
      });
    } finally {
      if (mounted) setState(() => _isPickingFile = false);
    }
  }

  Future<void> _downloadVersion({
    required Milestone milestone,
    required SubmissionVersion version,
  }) async {
    if (version.sourceType != 'file' || _downloadingVersionId != null) return;
    setState(() {
      _downloadingVersionId = version.id;
      _downloadError = null;
    });
    try {
      final bytes = await widget.workspace.downloadSubmissionFile(
        milestoneId: milestone.id,
        versionId: version.id,
      );
      if (!mounted) return;
      if (bytes == null) {
        setState(() {
          _downloadError = 'Submission file could not be found on the server.';
        });
        return;
      }
      final filename = version.originalFilename ?? version.displaySource;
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
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _downloadError = e.message);
    } finally {
      if (mounted) setState(() => _downloadingVersionId = null);
    }
  }

  Future<void> _openTaskDetail(TaskItem task) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: GtColors.surfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.9,
        child: TaskDetailSheet(
          session: widget.session,
          workspace: widget.workspace,
          taskId: task.id,
          testPlatformOverride: widget.testPlatformOverride,
        ),
      ),
    );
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
        _selectedFileMediaType = null;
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

    final nextIdx = nodes.indexWhere((n) => n.isCurrent);
    final nextLabel = nextIdx >= 0
        ? 'Stage ${nextIdx + 1} of ${nodes.length}'
        : null;

    return Scaffold(
      backgroundColor: GtColors.offWhite,
      body: RefreshIndicator(
        onRefresh: () => widget.workspace.refreshMilestone(milestone.id),
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            ClipRRect(
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(32),
              ),
              child: Container(
                color: GtColors.statusNavy,
                child: Stack(
                  children: [
                    const Positioned.fill(child: GtNavyBackdrop()),
                    Padding(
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
                            GtRiseIn(
                              delay: const Duration(milliseconds: 140),
                              child: Text(
                                'MILESTONE APPROVED',
                                style: GtTheme.body(
                                  size: 12,
                                  weight: FontWeight.w700,
                                  color: GtColors.statusSoftBlue,
                                  letterSpacing: 1.5,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            GtRiseIn(
                              delay: const Duration(milliseconds: 200),
                              child: Text(
                                milestone.name,
                                textAlign: TextAlign.center,
                                style: GtTheme.display(
                                  size: 26,
                                  color: GtColors.surfaceWhite,
                                  height: 1.15,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            GtRiseIn(
                              delay: const Duration(milliseconds: 250),
                              child: Text(
                                review != null
                                    ? 'Approved by supervisor · ${DateFormat('d MMM yyyy').format(review.reviewedAt.toLocal())}'
                                    : 'Approved by assigned supervisor',
                                textAlign: TextAlign.center,
                                style: GtTheme.body(
                                  size: 13,
                                  color: GtColors.statusSoftBlue,
                                ),
                              ),
                            ),
                          ],
                        ),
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
                  GtRiseIn(
                    delay: const Duration(milliseconds: 120),
                    child: Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: GtColors.surfaceWhite,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: GtColors.cardBorder),
                      ),
                      child: Column(
                        children: [
                          SizedBox(
                            width: double.infinity,
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                Text(
                                  'PROJECT PROGRESS',
                                  style: GtTheme.body(
                                    size: 12,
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
                                        text:
                                            ' of $totalCount milestones approved',
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          GtStageTrack(
                            nodes: nodes,
                            onDark: false,
                            startLabel: milestones.isNotEmpty ? 'Start' : null,
                            currentLabel: milestones.length > 2
                                ? nextLabel
                                : null,
                            endLabel: milestones.length > 1 ? 'Finish' : null,
                          ),
                        ],
                      ),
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
                                fontSize: 11,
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
                        const Divider(),
                        _DetailRow(
                          label: latest.sourceType == 'file' ? 'File' : 'Link',
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  latest.displaySource,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: GtTheme.body(
                                    size: 13,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (latest.sourceType == 'file')
                                IconButton(
                                  key: Key(
                                    'approved_submission_download_${latest.id}',
                                  ),
                                  tooltip: 'Download submission',
                                  onPressed: _downloadingVersionId != null
                                      ? null
                                      : () => _downloadVersion(
                                          milestone: milestone,
                                          version: latest,
                                        ),
                                  icon: _downloadingVersionId == latest.id
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: GtRingSpinner(size: 18),
                                        )
                                      : const Icon(
                                          Icons.download_rounded,
                                          color: GtColors.burgundy,
                                        ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_downloadError != null) ...[
                    const SizedBox(height: 12),
                    GtErrorBanner(message: _downloadError!),
                  ],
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
      body: Stack(
        children: [
          const Positioned.fill(
            child: GtCanvasBackdrop(variant: GtCanvasVariant.detail),
          ),
          RefreshIndicator(
            color: GtColors.burgundy,
            onRefresh: () => widget.workspace.refreshMilestone(milestone.id),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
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
                          if (reviewStatus != ReviewStatus.approved)
                            GtStatusChip(
                              label: milestone.deadlineStatus.label,
                              foreground:
                                  milestone.deadlineStatus ==
                                      DeadlineStatus.overdue
                                  ? GtColors.supportingRed
                                  : GtColors.mutedInk,
                              background:
                                  milestone.deadlineStatus ==
                                      DeadlineStatus.overdue
                                  ? GtColors.errorBg
                                  : GtColors.softDivider,
                              icon:
                                  milestone.deadlineStatus ==
                                      DeadlineStatus.overdue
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
                          style: GtTheme.body(
                            size: 14,
                            color: GtColors.mutedInk,
                          ),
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
                            size: 12,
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
                          style: GtTheme.body(
                            size: 12.5,
                            color: GtColors.mutedInk,
                          ),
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
                              ? 'Deadline passed — new submissions are marked Late.'
                              : 'Upload a file (max 20 MiB) or paste an HTTPS link.',
                          style: GtTheme.body(
                            size: 13,
                            color:
                                milestone.deadlineStatus ==
                                    DeadlineStatus.overdue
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
                                hintText:
                                    'https://example.org/submissions/srs-v1',
                              ),
                            ),
                          )
                        else
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              OutlinedButton.icon(
                                key: const Key('submission_pick_file_button'),
                                onPressed: _isSubmitting || _isPickingFile
                                    ? null
                                    : _pickFile,
                                icon: _isPickingFile
                                    ? const GtRingSpinner(size: 16)
                                    : const Icon(
                                        Icons.attach_file_rounded,
                                        size: 18,
                                      ),
                                label: Text(
                                  _isPickingFile
                                      ? 'Reading selected file…'
                                      : (_selectedFileName ??
                                            'Choose .pdf, .docx, .pptx, .png, .jpg, .zip, .txt'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (_selectedFileName != null &&
                                  _selectedFileBytes != null) ...[
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${PickedFileHelper.formatByteSize(_selectedFileBytes!.length)}${_selectedFileMediaType != null ? ' · $_selectedFileMediaType' : ''}',
                                        style: GtTheme.body(
                                          size: 12,
                                          color: GtColors.mutedInk,
                                        ),
                                      ),
                                    ),
                                    TextButton(
                                      key: const Key(
                                        'submission_clear_file_button',
                                      ),
                                      onPressed: _isSubmitting
                                          ? null
                                          : () => setState(() {
                                              _selectedFileName = null;
                                              _selectedFileMediaType = null;
                                              _selectedFileBytes = null;
                                            }),
                                      child: const Text('Remove'),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 52,
                          child: FilledButton(
                            key: const Key('submission_submit_button'),
                            onPressed: _isSubmitting
                                ? null
                                : () =>
                                      _submitDeliverable(milestone, isRevision),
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
                    child: Row(
                      children: [
                        const Icon(
                          Icons.hourglass_top_rounded,
                          size: 18,
                          color: GtColors.statusNavy,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'v${latest.versionNumber} is awaiting supervisor review.',
                            style: GtTheme.body(
                              size: 13,
                              weight: FontWeight.w600,
                              color: GtColors.statusNavy,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                ..._buildLinkedTasksSection(milestone),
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
                if (_downloadError != null) ...[
                  GtErrorBanner(message: _downloadError!),
                  const SizedBox(height: 10),
                ],
                if (versions.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: GtColors.surfaceWhite,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: GtColors.cardBorder),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: const BoxDecoration(
                            color: GtColors.softBlush,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.upload_file_outlined,
                            size: 18,
                            color: GtColors.burgundy,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'No submissions yet.',
                            style: GtTheme.body(
                              size: 14,
                              color: GtColors.mutedInk,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ...versions.reversed.map(
                    (v) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _VersionTile(
                        version: v,
                        submitterName: widget.workspace.memberName(
                          v.submittedBy,
                        ),
                        isDownloading: _downloadingVersionId == v.id,
                        downloadDisabled: _downloadingVersionId != null,
                        onDownload: v.sourceType == 'file'
                            ? () => _downloadVersion(
                                milestone: milestone,
                                version: v,
                              )
                            : null,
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

  List<Widget> _buildLinkedTasksSection(Milestone milestone) {
    final linkedTasks = widget.workspace.tasks
        .where((t) => t.milestoneId == milestone.id)
        .toList(growable: false);
    if (linkedTasks.isEmpty) return const [];
    return [
      Text(
        'LINKED TASKS (${linkedTasks.length})',
        style: GtTheme.body(
          size: 12,
          weight: FontWeight.w700,
          color: GtColors.mutedInk,
          letterSpacing: 1.2,
        ),
      ),
      const SizedBox(height: 10),
      ...linkedTasks.map(
        (task) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: GtColors.surfaceWhite,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              key: Key('milestone_linked_task_${task.id}'),
              borderRadius: BorderRadius.circular(16),
              onTap: () => _openTaskDetail(task),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: GtColors.cardBorder),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            task.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GtTheme.body(
                              size: 14,
                              weight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              GtStatusChip(
                                label: task.status.label,
                                foreground: switch (task.status) {
                                  TaskStatus.done => GtColors.statusNavy,
                                  TaskStatus.inProgress =>
                                    GtColors.statusCobalt,
                                  TaskStatus.todo => GtColors.mutedInk,
                                },
                                background: switch (task.status) {
                                  TaskStatus.done => GtColors.statusBlueBg,
                                  TaskStatus.inProgress =>
                                    GtColors.statusBlueBg,
                                  TaskStatus.todo => GtColors.softDivider,
                                },
                              ),
                              Text(
                                widget.workspace.memberName(task.assigneeId),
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
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: GtColors.mutedInk,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 10),
    ];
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
  const _VersionTile({
    required this.version,
    required this.submitterName,
    this.isDownloading = false,
    this.downloadDisabled = false,
    this.onDownload,
  });

  final SubmissionVersion version;
  final String submitterName;
  final bool isDownloading;
  final bool downloadDisabled;
  final VoidCallback? onDownload;

  @override
  Widget build(BuildContext context) {
    final sizeLabel = version.fileSizeBytes != null
        ? ' · ${PickedFileHelper.formatByteSize(version.fileSizeBytes!)}'
        : '';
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
                '${version.reviewStatus.label} · ${version.receiptCode}',
                style: GtTheme.body(
                  size: 12,
                  weight: FontWeight.w700,
                  color: GtColors.mutedInk,
                  tabular: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${version.displaySource}$sizeLabel',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GtTheme.body(size: 14, weight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Submitted by $submitterName · ${DateFormat('d MMM · HH:mm').format(version.submittedAt.toLocal())}',
                      style: GtTheme.body(size: 12.5, color: GtColors.mutedInk),
                    ),
                  ],
                ),
              ),
              if (onDownload != null)
                IconButton(
                  key: Key('submission_download_${version.id}'),
                  tooltip: 'Download file',
                  onPressed: downloadDisabled ? null : onDownload,
                  icon: isDownloading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: GtRingSpinner(size: 18),
                        )
                      : const Icon(
                          Icons.download_rounded,
                          color: GtColors.burgundy,
                        ),
                ),
            ],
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
