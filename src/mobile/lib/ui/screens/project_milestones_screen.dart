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

enum _MilestoneFilter {
  all('All'),
  open('Open'),
  overdue('Overdue'),
  inReview('In review'),
  returned('Returned'),
  approved('Approved');

  const _MilestoneFilter(this.label);
  final String label;
}

/// Project tab: team supervisor status, milestone progress track, search/filters,
/// and milestones list (`ms_project.dc.html`, `ms_milestones.dc.html`).
class ProjectMilestonesScreen extends StatefulWidget {
  const ProjectMilestonesScreen({
    super.key,
    required this.session,
    required this.workspace,
  });

  final SessionController session;
  final WorkspaceController workspace;

  @override
  State<ProjectMilestonesScreen> createState() =>
      _ProjectMilestonesScreenState();
}

class _ProjectMilestonesScreenState extends State<ProjectMilestonesScreen> {
  _MilestoneFilter _filter = _MilestoneFilter.all;
  bool _showSearch = false;
  String _searchQuery = '';
  final _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Milestone> _applyFilters(List<Milestone> milestones) {
    final q = _searchQuery.trim().toLowerCase();
    return milestones
        .where((m) {
          final status = widget.workspace.reviewStatusFor(m.id);
          final matchesFilter = switch (_filter) {
            _MilestoneFilter.all => true,
            _MilestoneFilter.open => status != ReviewStatus.approved,
            _MilestoneFilter.overdue =>
              m.deadlineStatus == DeadlineStatus.overdue &&
                  status != ReviewStatus.approved,
            _MilestoneFilter.inReview => status == ReviewStatus.pendingReview,
            _MilestoneFilter.returned => status == ReviewStatus.returned,
            _MilestoneFilter.approved => status == ReviewStatus.approved,
          };
          if (!matchesFilter) return false;
          if (q.isEmpty) return true;
          return m.name.toLowerCase().contains(q) ||
              (m.description?.toLowerCase().contains(q) ?? false);
        })
        .toList(growable: false);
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
            message: 'Create or join a team to view milestones.',
          );
        }

        if (widget.workspace.isLoading && widget.workspace.milestones.isEmpty) {
          return const GtLoadingState(message: 'Loading project milestones…');
        }

        if (widget.workspace.errorMessage != null &&
            widget.workspace.milestones.isEmpty) {
          return GtErrorState(
            title: 'Could not load milestones',
            message: widget.workspace.errorMessage!,
            onRetry: widget.workspace.refreshAll,
          );
        }

        final milestones = widget.workspace.milestones;
        final progress = widget.workspace.progress;
        final filtered = _applyFilters(milestones);

        var currentAssigned = false;
        final nodes = milestones.take(9).map((m) {
          final status = widget.workspace.reviewStatusFor(m.id);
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
          onRefresh: widget.workspace.refreshAll,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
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
                      ],
                    ),
                  ),
                  if (milestones.isNotEmpty)
                    IconButton(
                      key: const Key('milestones_search_toggle'),
                      tooltip: _showSearch
                          ? 'Close search'
                          : 'Search milestones',
                      onPressed: () => setState(() {
                        _showSearch = !_showSearch;
                        if (!_showSearch) {
                          _searchController.clear();
                          _searchQuery = '';
                        }
                      }),
                      icon: Icon(
                        _showSearch
                            ? Icons.search_off_rounded
                            : Icons.search_rounded,
                        color: GtColors.burgundy,
                      ),
                    ),
                ],
              ),
              if (_showSearch) ...[
                const SizedBox(height: 10),
                TextField(
                  key: const Key('milestones_search_field'),
                  controller: _searchController,
                  onChanged: (value) => setState(() => _searchQuery = value),
                  decoration: InputDecoration(
                    hintText: 'Search milestones…',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _searchQuery.isEmpty
                        ? null
                        : IconButton(
                            key: const Key('milestones_search_clear'),
                            tooltip: 'Clear search',
                            onPressed: () => setState(() {
                              _searchController.clear();
                              _searchQuery = '';
                            }),
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                  ),
                ),
              ],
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
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'MILESTONE PROGRESS',
                            style: GtTheme.body(
                              size: 11,
                              weight: FontWeight.w700,
                              color: GtColors.mutedInk,
                              letterSpacing: 1.1,
                            ),
                          ),
                          Text(
                            '${progress.milestones.approved} of ${progress.milestones.total} approved · ${progress.overallPercent}%',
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
              if (milestones.isNotEmpty) ...[
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _MilestoneFilter.values
                      .map((filter) {
                        final selected = _filter == filter;
                        return ChoiceChip(
                          key: Key('milestone_filter_${filter.name}'),
                          label: Text(filter.label),
                          selected: selected,
                          onSelected: (_) => setState(() => _filter = filter),
                          selectedColor: GtColors.softBlush,
                          backgroundColor: GtColors.surfaceWhite,
                          side: BorderSide(
                            color: selected
                                ? GtColors.burgundy
                                : GtColors.cardBorder,
                          ),
                          labelStyle: GtTheme.body(
                            size: 12,
                            weight: FontWeight.w700,
                            color: selected
                                ? GtColors.burgundy
                                : GtColors.mutedInk,
                          ),
                        );
                      })
                      .toList(growable: false),
                ),
              ],
              const SizedBox(height: 16),
              if (milestones.isEmpty)
                const GtEmptyState(
                  icon: Icons.flag_outlined,
                  title: 'No milestones scheduled',
                  message: 'Your assigned supervisor or programme coordinator creates milestones and deadlines for the team.',
                )
              else if (filtered.isEmpty)
                GtEmptyState(
                  icon: Icons.filter_alt_off_outlined,
                  title: 'No matching milestones',
                  message: 'No milestones match your active search or status filter.',
                  actionLabel: 'Clear filters',
                  onAction: () => setState(() {
                    _filter = _MilestoneFilter.all;
                    _searchController.clear();
                    _searchQuery = '';
                  }),
                )
              else
                ...filtered.map((m) {
                  final status = widget.workspace.reviewStatusFor(m.id);
                  final versions =
                      widget.workspace.submissionsByMilestone[m.id] ?? const [];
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
                              session: widget.session,
                              workspace: widget.workspace,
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
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                GtStatusChip(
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
                if (latestVersion?.isLate ?? false) const GtLateBadge(),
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
