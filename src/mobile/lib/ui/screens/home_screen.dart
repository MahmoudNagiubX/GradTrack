import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/milestone_models.dart';
import '../../data/models/submission_models.dart';
import '../../data/models/task_models.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../widgets/gt_animations.dart';
import '../widgets/gt_progress_ring.dart';
import '../widgets/gt_stage_track.dart';
import '../widgets/gt_states.dart';
import 'focus_screen.dart';
import 'milestone_detail_screen.dart';
import 'notifications_screen.dart';

/// S01 Student Home dashboard (`m_home.dc.html`).
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.session,
    required this.workspace,
    required this.onOpenProjectTab,
    required this.onOpenTasksTab,
    required this.onOpenAddTask,
  });

  final SessionController session;
  final WorkspaceController workspace;
  final VoidCallback onOpenProjectTab;
  final VoidCallback onOpenTasksTab;
  final VoidCallback onOpenAddTask;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([session, workspace]),
      builder: (context, _) {
        final user = session.currentUser;
        final team = session.selectedTeam;

        if (user == null || team == null) {
          return const GtEmptyState(
            title: 'No active team',
            message: 'Create or join a team to see project progress.',
          );
        }

        if (workspace.isLoading && workspace.progress == null) {
          return const GtLoadingState(message: 'Loading project dashboard…');
        }

        if (workspace.errorMessage != null && workspace.progress == null) {
          return GtErrorState(
            title: 'Could not load dashboard',
            message: workspace.errorMessage!,
            onRetry: workspace.refreshAll,
          );
        }

        final progress = workspace.progress;
        final milestones = workspace.milestones;
        final featured = workspace.featuredMilestone;
        final unreadCount = workspace.unreadReminderCount;
        final nowLocal = DateTime.now();
        final openMyTasks = workspace.myTasks.where((t) => !t.isDone).toList()
          ..sort((a, b) {
            if (a.dueAt == null && b.dueAt == null) return 0;
            if (a.dueAt == null) return 1;
            if (b.dueAt == null) return -1;
            return a.dueAt!.compareTo(b.dueAt!);
          });
        final dueSoonTasks = openMyTasks.take(3).toList();

        final trackNodes = _buildMilestoneTrackNodes(milestones);
        final firstFeaturedIdx = trackNodes.indexWhere((n) => n.isCurrent);
        final currentMilestoneLabel = firstFeaturedIdx >= 0
            ? milestones[firstFeaturedIdx].name
            : (milestones.isNotEmpty ? milestones.last.name : null);

        return RefreshIndicator(
          color: GtColors.burgundy,
          onRefresh: workspace.refreshAll,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
            children: [
              GtRiseIn(
                child: Row(
                  children: [
                    _HeaderAvatar(
                      session: session,
                      displayName: user.displayName,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            DateFormat('EEEE, d MMM').format(nowLocal),
                            style: GtTheme.body(
                              size: 12,
                              color: GtColors.mutedInk,
                            ),
                          ),
                          Text(
                            '${_greetingForHour(nowLocal.hour)}, ${user.firstName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GtTheme.display(
                              size: 20,
                              letterSpacing: -0.02,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _NotificationBellButton(
                      unreadCount: unreadCount,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => NotificationsScreen(
                              session: session,
                              workspace: workspace,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              if (workspace.errorMessage != null) ...[
                const SizedBox(height: 12),
                GtErrorBanner(
                  message: workspace.errorMessage!,
                  onRetry: workspace.refreshAll,
                ),
              ],
              const SizedBox(height: 16),
              // Hero burgundy progress card
              GtRiseIn(
                delay: const Duration(milliseconds: 50),
                child: Container(
                  decoration: BoxDecoration(
                    color: GtColors.burgundy,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(painter: _HeroWavePainter()),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                GtProgressRing(
                                  progress: progress?.overallRatio ?? 0.0,
                                  centerLabel:
                                      '${progress?.overallPercent ?? 0}%',
                                  subLabel: 'OVERALL',
                                  countTarget: progress?.overallPercent ?? 0,
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'ACTIVE TEAM · ${team.name.toUpperCase()}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GtTheme.body(
                                          size: 11,
                                          weight: FontWeight.w700,
                                          color: GtColors.roseText,
                                          letterSpacing: 1.1,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        team.name,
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
                                        progress == null
                                            ? 'Loading team metrics…'
                                            : '${progress.milestones.approved} of ${progress.milestones.total} milestones approved · ${progress.tasks.done}/${progress.tasks.total} tasks done',
                                        style: GtTheme.body(
                                          size: 13,
                                          color: GtColors.roseText,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            GtStageTrack(
                              nodes: trackNodes,
                              onDark: true,
                              startLabel: milestones.isNotEmpty
                                  ? milestones.first.name
                                  : null,
                              currentLabel: milestones.length > 2
                                  ? currentMilestoneLabel
                                  : null,
                              endLabel: milestones.length > 1
                                  ? milestones.last.name
                                  : null,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // Featured Next Milestone card
              GtRiseIn(
                delay: const Duration(milliseconds: 110),
                child: featured != null
                    ? _NextMilestoneCard(
                        milestone: featured,
                        reviewStatus: workspace.reviewStatusFor(featured.id),
                        versionCount:
                            workspace
                                .submissionsByMilestone[featured.id]
                                ?.length ??
                            0,
                        isStudent: user.isStudent,
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => MilestoneDetailScreen(
                                session: session,
                                workspace: workspace,
                                milestoneId: featured.id,
                              ),
                            ),
                          );
                        },
                      )
                    : _EmptyMilestoneCard(
                        supervisorAssigned: team.supervisorId != null,
                        onOpenProject: onOpenProjectTab,
                      ),
              ),
              const SizedBox(height: 16),
              // Quick action buttons
              GtRiseIn(
                delay: const Duration(milliseconds: 170),
                child: Row(
                  children: [
                    Expanded(
                      child: _QuickActionButton(
                        icon: session.isCurrentUserTeamLeader
                            ? Icons.add_rounded
                            : Icons.checklist_rounded,
                        label: session.isCurrentUserTeamLeader
                            ? 'Add task'
                            : 'Tasks',
                        onTap: session.isCurrentUserTeamLeader
                            ? onOpenAddTask
                            : onOpenTasksTab,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _QuickActionButton(
                        icon: Icons.upload_rounded,
                        label: 'Upload',
                        onTap: () {
                          if (featured != null) {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => MilestoneDetailScreen(
                                  session: session,
                                  workspace: workspace,
                                  milestoneId: featured.id,
                                ),
                              ),
                            );
                          } else {
                            onOpenProjectTab();
                          }
                        },
                      ),
                    ),
                    if (user.isStudent) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: _QuickActionButton(
                          icon: Icons.timer_outlined,
                          label: 'Focus',
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => FocusScreen(
                                  session: session,
                                  workspace: workspace,
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 18),
              // My tasks due soon
              GtRiseIn(
                delay: const Duration(milliseconds: 220),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'My tasks due soon',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GtTheme.display(size: 17),
                          ),
                        ),
                        TextButton(
                          onPressed: onOpenTasksTab,
                          child: const Text('See all'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (dueSoonTasks.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: GtColors.surfaceWhite,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: GtColors.cardBorder),
                        ),
                        child: Text(
                          user.isStudent
                              ? 'No open tasks assigned to you right now.'
                              : 'Viewing team progress as ${user.systemRole}.',
                          style: GtTheme.body(
                            size: 14,
                            color: GtColors.mutedInk,
                          ),
                        ),
                      )
                    else
                      ...dueSoonTasks.map(
                        (task) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _DueSoonTaskTile(
                            task: task,
                            onTap: onOpenTasksTab,
                          ),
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

  List<GtTrackNode> _buildMilestoneTrackNodes(List<Milestone> milestones) {
    if (milestones.isEmpty) return const [];
    final sliced = milestones.take(9).toList();
    var assignedCurrent = false;
    return List.generate(sliced.length, (i) {
      final m = sliced[i];
      final status = workspace.reviewStatusFor(m.id);
      final done = status == ReviewStatus.approved;
      var current = false;
      if (!done && !assignedCurrent) {
        current = true;
        assignedCurrent = true;
      }
      return GtTrackNode(label: m.name, isCompleted: done, isCurrent: current);
    });
  }

  String _greetingForHour(int hour) {
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }
}

class _HeaderAvatar extends StatelessWidget {
  const _HeaderAvatar({required this.session, required this.displayName});

  final SessionController session;
  final String displayName;

  @override
  Widget build(BuildContext context) {
    final bytes = session.avatarBytes;
    if (bytes != null && bytes.isNotEmpty) {
      return ClipOval(
        child: Image.memory(bytes, width: 44, height: 44, fit: BoxFit.cover),
      );
    }
    return GtInitialsAvatar(displayName: displayName, size: 44);
  }
}

class _NotificationBellButton extends StatelessWidget {
  const _NotificationBellButton({
    required this.unreadCount,
    required this.onTap,
  });

  final int unreadCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: unreadCount > 0
          ? 'Notifications, $unreadCount unread'
          : 'Notifications',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: GtColors.surfaceWhite,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: GtColors.cardBorder),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              const Icon(
                Icons.notifications_none_rounded,
                color: GtColors.ink,
                size: 22,
              ),
              if (unreadCount > 0)
                Positioned(
                  top: 9,
                  right: 10,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: GtColors.accentCrimson,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: GtColors.surfaceWhite,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NextMilestoneCard extends StatelessWidget {
  const _NextMilestoneCard({
    required this.milestone,
    required this.reviewStatus,
    required this.versionCount,
    required this.isStudent,
    required this.onTap,
  });

  final Milestone milestone;
  final ReviewStatus reviewStatus;
  final int versionCount;
  final bool isStudent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final localDue = milestone.dueAt.toLocal();
    final diff = milestone.dueAt.difference(DateTime.now().toUtc());
    final String timingBadge;
    if (milestone.deadlineStatus == DeadlineStatus.overdue) {
      timingBadge = 'Overdue';
    } else if (diff.inDays >= 1) {
      timingBadge = 'Due in ${diff.inDays}d';
    } else if (diff.inHours >= 1) {
      timingBadge = 'Due in ${diff.inHours}h';
    } else {
      timingBadge = milestone.deadlineStatus.label;
    }

    final (Color chipFg, Color chipBg) = _reviewColors(reviewStatus);
    final String footerText;
    final String ctaText;
    if (reviewStatus == ReviewStatus.returned) {
      footerText = 'Read feedback and upload v${versionCount + 1}';
      ctaText = isStudent ? 'Upload v${versionCount + 1}' : 'View feedback';
    } else if (reviewStatus == ReviewStatus.approved) {
      footerText = 'Milestone approved';
      ctaText = 'View seal';
    } else if (reviewStatus == ReviewStatus.pendingReview) {
      footerText = 'Version $versionCount awaiting supervisor review';
      ctaText = 'View receipt';
    } else {
      footerText = isStudent
          ? 'Submit a file or HTTPS link'
          : 'Awaiting student submission';
      ctaText = isStudent ? 'Submit' : 'Details';
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: GtColors.surfaceWhite,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: GtColors.cardBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'NEXT MILESTONE',
                  style: GtTheme.body(
                    size: 11,
                    weight: FontWeight.w700,
                    color: GtColors.mutedInk,
                    letterSpacing: 1.0,
                  ),
                ),
                GtStatusChip(
                  label: timingBadge,
                  foreground: milestone.deadlineStatus == DeadlineStatus.overdue
                      ? GtColors.supportingRed
                      : GtColors.roseChipInk,
                  background: milestone.deadlineStatus == DeadlineStatus.overdue
                      ? GtColors.errorBg
                      : GtColors.offWhite,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(milestone.name, style: GtTheme.display(size: 18)),
                ),
                const SizedBox(width: 8),
                GtStatusChip(
                  label: reviewStatus.label,
                  foreground: chipFg,
                  background: chipBg,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Due ${DateFormat('EEE d MMM · HH:mm').format(localDue)}',
              style: GtTheme.body(size: 13, color: GtColors.mutedInk),
            ),
            const SizedBox(height: 12),
            const Divider(),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(footerText, style: GtTheme.body(size: 13)),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      ctaText,
                      style: GtTheme.body(
                        size: 14,
                        weight: FontWeight.w700,
                        color: GtColors.burgundy,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      size: 16,
                      color: GtColors.burgundy,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  (Color, Color) _reviewColors(ReviewStatus status) {
    switch (status) {
      case ReviewStatus.approved:
        return (GtColors.statusNavy, GtColors.statusBlueBg);
      case ReviewStatus.pendingReview:
        return (GtColors.statusCobalt, GtColors.statusBlueBg);
      case ReviewStatus.returned:
        return (GtColors.supportingRed, GtColors.errorBg);
      case ReviewStatus.notSubmitted:
        return (GtColors.burgundy, GtColors.softBlush);
    }
  }
}

class _EmptyMilestoneCard extends StatelessWidget {
  const _EmptyMilestoneCard({
    required this.supervisorAssigned,
    required this.onOpenProject,
  });

  final bool supervisorAssigned;
  final VoidCallback onOpenProject;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onOpenProject,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: GtColors.surfaceWhite,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: GtColors.cardBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'MILESTONES',
              style: GtTheme.body(
                size: 11,
                weight: FontWeight.w700,
                color: GtColors.mutedInk,
                letterSpacing: 1.0,
              ),
            ),
            const SizedBox(height: 8),
            Text('No milestones yet', style: GtTheme.display(size: 18)),
            const SizedBox(height: 4),
            Text(
              supervisorAssigned
                  ? 'Your supervisor or coordinator has not created milestones for this team yet.'
                  : 'Waiting for coordinator to assign a supervisor and create milestones.',
              style: GtTheme.body(size: 13, color: GtColors.mutedInk),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  const _QuickActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          color: GtColors.surfaceWhite,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: GtColors.cardBorder),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: GtColors.burgundy),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GtTheme.body(size: 13, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DueSoonTaskTile extends StatelessWidget {
  const _DueSoonTaskTile({required this.task, required this.onTap});

  final TaskItem task;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final nowUtc = DateTime.now().toUtc();
    final isUrgent =
        task.priority == TaskPriority.high || task.isOverdueAt(nowUtc);
    final barColor = isUrgent ? GtColors.supportingRed : GtColors.outlineInk;
    final dueLabel = task.dueAt != null
        ? DateFormat('d MMM').format(task.dueAt!.toLocal())
        : 'No due date';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: GtColors.surfaceWhite,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: GtColors.cardBorder),
        ),
        child: IntrinsicHeight(
          child: Row(
            children: [
              Container(
                width: 4,
                decoration: BoxDecoration(
                  color: barColor,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GtTheme.body(size: 14, weight: FontWeight.w600),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${task.status.label} · ${task.priority.label}',
                      style: GtTheme.body(size: 12, color: GtColors.mutedInk),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                dueLabel,
                style: GtTheme.body(
                  size: 12,
                  weight: FontWeight.w700,
                  color: isUrgent ? GtColors.supportingRed : GtColors.mutedInk,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final wave = Path()
      ..moveTo(-10, size.height * 0.82)
      ..cubicTo(
        size.width * 0.22,
        size.height * 0.62,
        size.width * 0.38,
        size.height * 0.98,
        size.width * 0.62,
        size.height * 0.74,
      )
      ..cubicTo(
        size.width * 0.84,
        size.height * 0.52,
        size.width * 0.96,
        size.height * 0.56,
        size.width + 20,
        size.height * 0.62,
      );
    canvas.drawPath(
      wave,
      Paint()
        ..color = GtColors.offWhite.withValues(alpha: 0.14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.drawCircle(
      Offset(size.width * 0.88, size.height * 0.14),
      76,
      Paint()
        ..color = GtColors.offWhite.withValues(alpha: 0.08)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
