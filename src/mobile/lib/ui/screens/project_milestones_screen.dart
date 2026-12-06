import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/milestone_models.dart';
import '../../data/models/submission_models.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../widgets/gt_stage_track.dart';
import '../widgets/gt_states.dart';
import 'milestone_detail_screen.dart';

/// Project tab: team supervisor status, milestone progress track, and milestones list.
class ProjectMilestonesScreen extends StatelessWidget {
  const ProjectMilestonesScreen({
    super.key,
    required this.session,
    required this.workspace,
  });

  final SessionController session;
  final WorkspaceController workspace;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([session, workspace]),
      builder: (context, _) {
        final team = session.selectedTeam;
        if (team == null) {
          return const GtEmptyState(
            title: 'No active team',
            message: 'Create or join a team to view milestones.',
          );
        }

        if (workspace.isLoading && workspace.milestones.isEmpty) {
          return const GtLoadingState(message: 'Loading project milestones…');
        }

        if (workspace.errorMessage != null && workspace.milestones.isEmpty) {
          return GtErrorState(
            title: 'Could not load milestones',
            message: workspace.errorMessage!,
            onRetry: workspace.refreshAll,
          );
        }

        final milestones = workspace.milestones;
        final progress = workspace.progress;

        var currentAssigned = false;
        final nodes = milestones.take(9).map((m) {
          final status = workspace.reviewStatusFor(m.id);
          final done = status == ReviewStatus.approved;
          var current = false;
          if (!done && !currentAssigned) {
            current = true;
            currentAssigned = true;
          }
          return GtTrackNode(
            label: m.name,
            isCompleted: done,
            isCurrent: current,
          );
        }).toList();

        return RefreshIndicator(
          color: GtColors.burgundy,
          onRefresh: workspace.refreshAll,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
            children: [
              Text(
                'PROJECT MILESTONES',
                style: GtTheme.body(
                  size: 11,
                  weight: FontWeight.w700,
                  color: GtColors.burgundy,
                  letterSpacing: 1.3,
                ),
              ),
              const SizedBox(height: 4),
              Text(team.name, style: GtTheme.display(size: 24)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  GtStatusChip(
                    label: team.supervisorId != null
                        ? 'Supervisor assigned'
                        : 'Supervisor unassigned',
                    foreground: team.supervisorId != null
                        ? GtColors.statusNavy
                        : GtColors.mutedInk,
                    background: team.supervisorId != null
                        ? GtColors.statusBlueBg
                        : GtColors.softDivider,
                    icon: team.supervisorId != null
                        ? Icons.verified_user_outlined
                        : Icons.person_off_outlined,
                  ),
                  GtStatusChip(
                    label: '${team.members.length} members',
                    foreground: GtColors.burgundy,
                    background: GtColors.softBlush,
                    icon: Icons.groups_outlined,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (progress != null)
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
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'MILESTONE PROGRESS',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GtTheme.body(
                                size: 11,
                                weight: FontWeight.w700,
                                color: GtColors.mutedInk,
                                letterSpacing: 1.1,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${progress.milestones.approved} of ${progress.milestones.total} approved',
                            style: GtTheme.body(
                              size: 13,
                              weight: FontWeight.w700,
                              color: GtColors.burgundy,
                              tabular: true,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      GtStageTrack(nodes: nodes, onDark: false),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              if (milestones.isEmpty)
                const GtEmptyState(
                  icon: Icons.flag_outlined,
                  title: 'No milestones scheduled',
                  message: 'Your assigned supervisor or programme coordinator creates milestones and deadlines for the team.',
                )
              else
                ...milestones.map((m) {
                  final status = workspace.reviewStatusFor(m.id);
                  final versions =
                      workspace.submissionsByMilestone[m.id] ?? const [];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _MilestoneListTile(
                      milestone: m,
                      reviewStatus: status,
                      latestVersion: versions.isNotEmpty ? versions.last : null,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => MilestoneDetailScreen(
                              session: session,
                              workspace: workspace,
                              milestoneId: m.id,
                            ),
                          ),
                        );
                      },
                    ),
                  );
                }),
            ],
          ),
        );
      },
    );
  }
}

class _MilestoneListTile extends StatelessWidget {
  const _MilestoneListTile({
    required this.milestone,
    required this.reviewStatus,
    required this.latestVersion,
    required this.onTap,
  });

  final Milestone milestone;
  final ReviewStatus reviewStatus;
  final SubmissionVersion? latestVersion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = switch (reviewStatus) {
      ReviewStatus.approved => (GtColors.statusNavy, GtColors.statusBlueBg),
      ReviewStatus.pendingReview => (
        GtColors.statusCobalt,
        GtColors.statusBlueBg,
      ),
      ReviewStatus.returned => (GtColors.supportingRed, GtColors.errorBg),
      ReviewStatus.notSubmitted => (GtColors.burgundy, GtColors.softBlush),
    };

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
              children: [
                Flexible(
                  child: GtStatusChip(
                    label: reviewStatus.label,
                    foreground: fg,
                    background: bg,
                    icon: switch (reviewStatus) {
                      ReviewStatus.notSubmitted =>
                        Icons.radio_button_unchecked_rounded,
                      ReviewStatus.pendingReview => Icons.hourglass_top_rounded,
                      ReviewStatus.returned => Icons.feedback_outlined,
                      ReviewStatus.approved => Icons.verified_outlined,
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  milestone.deadlineStatus.label,
                  style: GtTheme.body(
                    size: 12,
                    weight: FontWeight.w700,
                    color: milestone.deadlineStatus == DeadlineStatus.overdue
                        ? GtColors.supportingRed
                        : GtColors.mutedInk,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(milestone.name, style: GtTheme.display(size: 18)),
            if (milestone.description != null &&
                milestone.description!.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                milestone.description!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GtTheme.body(size: 13, color: GtColors.mutedInk),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Icons.event_outlined,
                  size: 15,
                  color: GtColors.mutedInk,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Due ${DateFormat('d MMM yyyy · HH:mm').format(milestone.dueAt.toLocal())}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GtTheme.body(size: 12, color: GtColors.mutedInk),
                  ),
                ),
                const SizedBox(width: 8),
                if (latestVersion != null)
                  Text(
                    'v${latestVersion!.versionNumber}',
                    style: GtTheme.body(
                      size: 12,
                      weight: FontWeight.w700,
                      color: GtColors.burgundy,
                    ),
                  ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: GtColors.mutedInk,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
