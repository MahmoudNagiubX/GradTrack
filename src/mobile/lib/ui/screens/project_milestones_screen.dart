import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/motion/gt_motion.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/milestone_models.dart';
import '../../data/models/progress_models.dart';
import '../../data/models/submission_models.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../widgets/gt_animations.dart';
import '../widgets/gt_illustrations.dart';
import '../widgets/gt_progress_ring.dart';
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

/// Project tab: team supervisor status, milestone progress hero & lifecycle path,
/// search/filters, and chronologically ordered milestones.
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

  List<Milestone> _orderedMilestones(List<Milestone> source) {
    final sorted = List<Milestone>.from(source);
    sorted.sort((a, b) {
      final dueCmp = a.dueAt.compareTo(b.dueAt);
      if (dueCmp != 0) return dueCmp;
      return a.createdAt.compareTo(b.createdAt);
    });
    return sorted;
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

  int _countForFilter(List<Milestone> ordered, _MilestoneFilter filter) {
    return ordered.where((m) {
      final status = widget.workspace.reviewStatusFor(m.id);
      return switch (filter) {
        _MilestoneFilter.all => true,
        _MilestoneFilter.open => status != ReviewStatus.approved,
        _MilestoneFilter.overdue =>
          m.deadlineStatus == DeadlineStatus.overdue &&
              status != ReviewStatus.approved,
        _MilestoneFilter.inReview => status == ReviewStatus.pendingReview,
        _MilestoneFilter.returned => status == ReviewStatus.returned,
        _MilestoneFilter.approved => status == ReviewStatus.approved,
      };
    }).length;
  }

  String _heroFootnote(
    List<Milestone> ordered,
    TeamProgressSummary? progress,
    String? currentMilestoneName,
  ) {
    if (progress != null) {
      final notes = <String>[];
      if (progress.milestones.returned > 0) {
        notes.add('${progress.milestones.returned} returned');
      }
      if (progress.milestones.overdue > 0) {
        notes.add('${progress.milestones.overdue} overdue');
      }
      if (notes.isNotEmpty) {
        return notes.join(' · ');
      }
    }
    if (currentMilestoneName != null) {
      return 'Next: $currentMilestoneName';
    }
    if (ordered.isNotEmpty) {
      return 'All milestones approved';
    }
    return 'Milestones appear along this track';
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
          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
            children: const [
              GtSkeletonBox(width: 150, height: 18, borderRadius: 8),
              SizedBox(height: 14),
              GtSkeletonCard(lines: 3),
              SizedBox(height: 14),
              GtSkeletonCard(lines: 2),
              SizedBox(height: 12),
              GtSkeletonCard(lines: 2),
            ],
          );
        }

        if (widget.workspace.errorMessage != null &&
            widget.workspace.milestones.isEmpty) {
          return GtErrorState(
            title: 'Could not load milestones',
            message: widget.workspace.errorMessage!,
            onRetry: widget.workspace.refreshAll,
          );
        }

        final ordered = _orderedMilestones(widget.workspace.milestones);
        final progress = widget.workspace.progress;
        final filtered = _applyFilters(ordered);
        final isUnfilteredPath =
            _filter == _MilestoneFilter.all && _searchQuery.trim().isEmpty;

        final stepById = <String, int>{
          for (var i = 0; i < ordered.length; i++) ordered[i].id: i + 1,
        };

        String? currentMilestoneId;
        String? currentMilestoneName;
        var currentAssigned = false;
        final nodes = ordered.take(9).map((m) {
          final status = widget.workspace.reviewStatusFor(m.id);
          final done = status == ReviewStatus.approved;
          var current = false;
          if (!done && !currentAssigned) {
            current = true;
            currentAssigned = true;
            currentMilestoneId = m.id;
            currentMilestoneName = m.name;
          }
          return GtTrackNode(
            label: m.name,
            isCompleted: done,
            isCurrent: current,
          );
        }).toList();

        if (currentMilestoneId == null) {
          for (final m in ordered) {
            if (widget.workspace.reviewStatusFor(m.id) !=
                ReviewStatus.approved) {
              currentMilestoneId = m.id;
              currentMilestoneName = m.name;
              break;
            }
          }
        }

        Widget buildProjectHeader() => Stack(
          key: const Key('project_header'),
          clipBehavior: Clip.none,
          children: [
            const Positioned(
              top: -14,
              left: -18,
              right: -18,
              child: GtScreenTrackBackdrop(
                variant: GtBackdropVariant.milestones,
                height: 82,
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GtRiseIn(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'PROJECT',
                              style: GtTheme.body(
                                size: 12,
                                weight: FontWeight.w700,
                                color: GtColors.burgundy,
                                letterSpacing: 1.15,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              team.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GtTheme.display(size: 24),
                            ),
                            const SizedBox(height: 8),
                            _TeamContextLine(
                              supervisorAssigned: team.supervisorId != null,
                              memberCount: team.members.length,
                            ),
                          ],
                        ),
                      ),
                      if (ordered.isNotEmpty) ...[
                        const SizedBox(width: 10),
                        _HeaderIconButton(
                          key: const Key('milestones_search_toggle'),
                          tooltip: _showSearch
                              ? 'Close search'
                              : 'Search milestones',
                          active: _showSearch,
                          icon: _showSearch
                              ? Icons.search_off_rounded
                              : Icons.search_rounded,
                          onPressed: () => setState(() {
                            _showSearch = !_showSearch;
                            if (!_showSearch) {
                              _searchController.clear();
                              _searchQuery = '';
                            }
                          }),
                        ),
                      ],
                    ],
                  ),
                ),
                if (_showSearch)
                  GtRiseIn(
                    offsetY: 6,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: TextField(
                        key: const Key('milestones_search_field'),
                        controller: _searchController,
                        onChanged: (value) =>
                            setState(() => _searchQuery = value),
                        decoration: InputDecoration(
                          hintText: 'Search milestones…',
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 20,
                          ),
                          suffixIcon: _searchQuery.isEmpty
                              ? null
                              : IconButton(
                                  key: const Key('milestones_search_clear'),
                                  tooltip: 'Clear search',
                                  onPressed: () => setState(() {
                                    _searchController.clear();
                                    _searchQuery = '';
                                  }),
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
              ],
            ),
          ],
        );

        return Stack(
          children: [
            const Positioned.fill(
              child: GtCanvasBackdrop(variant: GtCanvasVariant.project),
            ),
            RefreshIndicator(
              color: GtColors.burgundy,
              onRefresh: widget.workspace.refreshAll,
              child: ordered.isEmpty
                  ? CustomScrollView(
                      key: const Key('project_empty_viewport'),
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(18, 14, 18, 0),
                          sliver: SliverToBoxAdapter(
                            child: buildProjectHeader(),
                          ),
                        ),
                        SliverLayoutBuilder(
                          builder: (context, constraints) {
                            final availableCardHeight =
                                constraints.viewportMainAxisExtent -
                                constraints.precedingScrollExtent -
                                72;
                            return SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  18,
                                  0,
                                  18,
                                  24,
                                ),
                                child: GtEmptyState(
                                  artKind: GtEmptyArtKind.milestones,
                                  artSize: 184,
                                  minCardHeight: availableCardHeight > 360
                                      ? availableCardHeight
                                      : 360,
                                  title: 'No milestones yet',
                                  message: 'Milestones will appear here.',
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
                      children: [
                        buildProjectHeader(),
                        if (ordered.isNotEmpty)
                          GtRiseIn(
                            delay: const Duration(milliseconds: 45),
                            child: GtFeatureCard(
                              borderRadius: 22,
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                14,
                                16,
                                13,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (progress != null) ...[
                                    Row(
                                      children: [
                                        GtProgressRing(
                                          progress: progress.overallRatio,
                                          centerLabel:
                                              '${progress.overallPercent}%',
                                          subLabel: 'OVERALL',
                                          size: 66,
                                          strokeWidth: 7,
                                          labelFontSize: 17,
                                          countTarget: progress.overallPercent,
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '${progress.milestones.approved} of ${progress.milestones.total} milestones approved',
                                                style: GtTheme.display(
                                                  size: 16,
                                                  color: GtColors.surfaceWhite,
                                                  height: 1.25,
                                                  tabular: true,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                _heroFootnote(
                                                  ordered,
                                                  progress,
                                                  currentMilestoneName,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: GtTheme.body(
                                                  size: 12.5,
                                                  weight: FontWeight.w500,
                                                  color: GtColors.roseText,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 11),
                                  ],
                                  GtStageTrack(
                                    nodes: nodes,
                                    onDark: true,
                                    startLabel: 'Start',
                                    currentLabel: currentMilestoneId != null
                                        ? 'Stage ${stepById[currentMilestoneId!] ?? 1} of ${ordered.length}'
                                        : 'Complete',
                                    endLabel: 'Handover',
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (ordered.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          GtRiseIn(
                            delay: const Duration(milliseconds: 90),
                            child: SingleChildScrollView(
                              key: const Key('milestones_filter_scroll'),
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: _MilestoneFilter.values
                                    .map((filter) {
                                      final selected = _filter == filter;
                                      final count = _countForFilter(
                                        ordered,
                                        filter,
                                      );
                                      final showCount =
                                          filter != _MilestoneFilter.all &&
                                          count > 0;
                                      return Padding(
                                        padding: const EdgeInsets.only(
                                          right: 6,
                                        ),
                                        child: _FilterPill(
                                          key: Key(
                                            'milestone_filter_${filter.name}',
                                          ),
                                          label: showCount
                                              ? '${filter.label} ($count)'
                                              : filter.label,
                                          selected: selected,
                                          onTap: () =>
                                              setState(() => _filter = filter),
                                        ),
                                      );
                                    })
                                    .toList(growable: false),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        AnimatedSwitcher(
                          duration: GtMotion.durationOrZero(
                            context,
                            GtMotion.standardDuration,
                          ),
                          switchInCurve: GtMotion.standard,
                          switchOutCurve: GtMotion.standard,
                          child: filtered.isEmpty
                              ? GtEmptyState(
                                  key: const ValueKey(
                                    'milestones_filtered_empty',
                                  ),
                                  icon: Icons.filter_alt_off_outlined,
                                  title: 'No matching milestones',
                                  message: 'No milestones match this search or filter.',
                                  actionLabel: 'Clear filters',
                                  onAction: () => setState(() {
                                    _filter = _MilestoneFilter.all;
                                    _searchController.clear();
                                    _searchQuery = '';
                                  }),
                                )
                              : Column(
                                  key: ValueKey(
                                    'milestones_list_${_filter.name}_$_searchQuery',
                                  ),
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 10,
                                      ),
                                      child: Text(
                                        isUnfilteredPath
                                            ? 'MILESTONE PATH (${filtered.length})'
                                            : '${_filter.label.toUpperCase()} (${filtered.length})',
                                        style: GtTheme.body(
                                          size: 12,
                                          weight: FontWeight.w700,
                                          color: GtColors.mutedInk,
                                          letterSpacing: 1.1,
                                        ),
                                      ),
                                    ),
                                    ...List.generate(filtered.length, (i) {
                                      final m = filtered[i];
                                      final status = widget.workspace
                                          .reviewStatusFor(m.id);
                                      final versions =
                                          widget
                                              .workspace
                                              .submissionsByMilestone[m.id] ??
                                          const [];
                                      final stepNumber =
                                          stepById[m.id] ?? (i + 1);
                                      final isCurrent =
                                          m.id == currentMilestoneId;
                                      final card = _MilestoneListTile(
                                        milestone: m,
                                        stepNumber: stepNumber,
                                        showStepBadge: !isUnfilteredPath,
                                        isCurrent: isCurrent,
                                        reviewStatus: status,
                                        latestVersion: versions.isNotEmpty
                                            ? versions.last
                                            : null,
                                        onTap: () {
                                          Navigator.of(context).push(
                                            GtTheme.pageRoute<void>(
                                              builder: (_) =>
                                                  MilestoneDetailScreen(
                                                    session: widget.session,
                                                    workspace: widget.workspace,
                                                    milestoneId: m.id,
                                                  ),
                                            ),
                                          );
                                        },
                                      );

                                      final row = isUnfilteredPath
                                          ? _MilestonePathRow(
                                              stepNumber: stepNumber,
                                              isFirst: i == 0,
                                              isLast: i == filtered.length - 1,
                                              isCompleted:
                                                  status ==
                                                  ReviewStatus.approved,
                                              isCurrent: isCurrent,
                                              isUrgent:
                                                  status ==
                                                      ReviewStatus.returned ||
                                                  (m.deadlineStatus ==
                                                          DeadlineStatus
                                                              .overdue &&
                                                      status !=
                                                          ReviewStatus
                                                              .approved),
                                              isInReview:
                                                  status ==
                                                  ReviewStatus.pendingReview,
                                              child: card,
                                            )
                                          : Padding(
                                              padding: const EdgeInsets.only(
                                                bottom: 12,
                                              ),
                                              child: card,
                                            );

                                      if (i < 4) {
                                        return GtRiseIn(
                                          delay: Duration(milliseconds: 40 * i),
                                          offsetY: 10,
                                          child: row,
                                        );
                                      }
                                      return row;
                                    }),
                                  ],
                                ),
                        ),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.active = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? GtColors.softBlush : GtColors.surfaceWhite,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: active ? GtColors.burgundy : GtColors.cardBorder,
            ),
          ),
          child: Tooltip(
            message: tooltip,
            child: Icon(
              icon,
              size: 20,
              color: active ? GtColors.burgundy : GtColors.ink,
            ),
          ),
        ),
      ),
    );
  }
}

class _TeamContextLine extends StatelessWidget {
  const _TeamContextLine({
    required this.supervisorAssigned,
    required this.memberCount,
  });

  final bool supervisorAssigned;
  final int memberCount;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: supervisorAssigned
                ? GtColors.statusBlueBg
                : GtColors.surfaceWhite,
            borderRadius: BorderRadius.circular(GtTheme.radiusPill),
            border: Border.all(
              color: supervisorAssigned
                  ? GtColors.statusCobalt.withValues(alpha: 0.2)
                  : GtColors.cardBorder,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                supervisorAssigned
                    ? Icons.verified_user_outlined
                    : Icons.person_off_outlined,
                size: 14,
                color: supervisorAssigned
                    ? GtColors.statusNavy
                    : GtColors.mutedInk,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  supervisorAssigned
                      ? 'Supervisor assigned'
                      : 'Supervisor unassigned',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GtTheme.body(
                    size: 12.5,
                    weight: FontWeight.w600,
                    color: supervisorAssigned
                        ? GtColors.statusNavy
                        : GtColors.mutedInk,
                  ),
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: GtColors.surfaceWhite,
            borderRadius: BorderRadius.circular(GtTheme.radiusPill),
            border: Border.all(color: GtColors.cardBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.groups_outlined,
                size: 14,
                color: GtColors.mutedInk,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  '$memberCount ${memberCount == 1 ? 'member' : 'members'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GtTheme.body(
                    size: 12.5,
                    weight: FontWeight.w600,
                    color: GtColors.mutedInk,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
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
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(GtTheme.radiusPill),
        child: AnimatedContainer(
          duration: GtMotion.durationOrZero(context, GtMotion.microDuration),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6.5),
          decoration: BoxDecoration(
            color: selected ? GtColors.softBlush : GtColors.surfaceWhite,
            borderRadius: BorderRadius.circular(GtTheme.radiusPill),
            border: Border.all(
              color: selected ? GtColors.burgundy : GtColors.cardBorder,
              width: selected ? 1.4 : 1.0,
            ),
          ),
          child: Text(
            label,
            style: GtTheme.body(
              size: 12.5,
              weight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? GtColors.burgundy : GtColors.mutedInk,
            ),
          ),
        ),
      ),
    );
  }
}

class _MilestonePathRow extends StatelessWidget {
  const _MilestonePathRow({
    required this.stepNumber,
    required this.isFirst,
    required this.isLast,
    required this.isCompleted,
    required this.isCurrent,
    required this.isUrgent,
    required this.isInReview,
    required this.child,
  });

  final int stepNumber;
  final bool isFirst;
  final bool isLast;
  final bool isCompleted;
  final bool isCurrent;
  final bool isUrgent;
  final bool isInReview;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final nodeBorder = isCompleted
        ? GtColors.burgundy
        : isUrgent
        ? GtColors.supportingRed
        : isInReview
        ? GtColors.statusCobalt
        : isCurrent
        ? GtColors.burgundy
        : GtColors.mutedBorder;
    final nodeBg = isCompleted ? GtColors.burgundy : GtColors.surfaceWhite;
    final connectorActive = GtColors.burgundy.withValues(alpha: 0.45);
    final connectorMuted = GtColors.cardBorder;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                SizedBox(
                  height: 20,
                  child: isFirst
                      ? null
                      : Center(
                          child: Container(
                            width: 2,
                            color: isCompleted
                                ? connectorActive
                                : connectorMuted,
                          ),
                        ),
                ),
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: nodeBg,
                    border: Border.all(
                      color: nodeBorder,
                      width: isCurrent ? 2.2 : 1.6,
                    ),
                    boxShadow: isCurrent
                        ? [
                            BoxShadow(
                              color: nodeBorder.withValues(alpha: 0.16),
                              blurRadius: 0,
                              spreadRadius: 3,
                            ),
                          ]
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: isCompleted
                      ? const Icon(
                          Icons.check_rounded,
                          size: 14,
                          color: GtColors.surfaceWhite,
                        )
                      : Text(
                          '$stepNumber',
                          style: GtTheme.body(
                            size: 12,
                            weight: FontWeight.w800,
                            color: isUrgent
                                ? GtColors.supportingRed
                                : isInReview
                                ? GtColors.statusCobalt
                                : isCurrent
                                ? GtColors.burgundy
                                : GtColors.mutedInk,
                            tabular: true,
                          ),
                        ),
                ),
                Expanded(
                  child: isLast
                      ? const SizedBox.shrink()
                      : Center(
                          child: Container(
                            width: 2,
                            color: isCompleted
                                ? connectorActive
                                : connectorMuted,
                          ),
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

class _MilestoneListTile extends StatelessWidget {
  const _MilestoneListTile({
    required this.milestone,
    required this.stepNumber,
    required this.showStepBadge,
    required this.isCurrent,
    required this.reviewStatus,
    required this.latestVersion,
    required this.onTap,
  });

  final Milestone milestone;
  final int stepNumber;
  final bool showStepBadge;
  final bool isCurrent;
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

    final isOverdueOpen =
        milestone.deadlineStatus == DeadlineStatus.overdue &&
        reviewStatus != ReviewStatus.approved;
    final isDueSoonOpen =
        milestone.deadlineStatus == DeadlineStatus.dueSoon &&
        reviewStatus != ReviewStatus.approved;
    final showDeadlineStatus = isOverdueOpen || isDueSoonOpen;
    final deadlineColor = isOverdueOpen
        ? GtColors.supportingRed
        : GtColors.roseChipInk;
    final deadlineIcon = isOverdueOpen
        ? Icons.warning_amber_rounded
        : Icons.schedule_rounded;
    final localDue = milestone.dueAt.toLocal();
    final dueFormatted = localDue.year == DateTime.now().year
        ? DateFormat('d MMM · HH:mm').format(localDue)
        : DateFormat('d MMM yyyy · HH:mm').format(localDue);

    return Material(
      color: GtColors.surfaceWhite,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isCurrent
                  ? GtColors.burgundy.withValues(alpha: 0.35)
                  : GtColors.cardBorder,
            ),
            boxShadow: [
              BoxShadow(
                color: GtColors.ink.withValues(alpha: 0.05),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (showStepBadge)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: GtColors.offWhite,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: GtColors.cardBorder),
                            ),
                            child: Text(
                              'Step $stepNumber',
                              style: GtTheme.body(
                                size: 11.5,
                                weight: FontWeight.w700,
                                color: GtColors.mutedInk,
                                tabular: true,
                              ),
                            ),
                          ),
                        GtStatusChip(
                          label: reviewStatus.label,
                          foreground: fg,
                          background: bg,
                          icon: switch (reviewStatus) {
                            ReviewStatus.notSubmitted =>
                              Icons.radio_button_unchecked_rounded,
                            ReviewStatus.pendingReview =>
                              Icons.hourglass_top_rounded,
                            ReviewStatus.returned => Icons.feedback_outlined,
                            ReviewStatus.approved => Icons.verified_outlined,
                          },
                        ),
                      ],
                    ),
                    if (latestVersion?.isLate ?? false)
                      const GtLateBadge()
                    else if (showDeadlineStatus)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(deadlineIcon, size: 14, color: deadlineColor),
                          const SizedBox(width: 4),
                          Text(
                            milestone.deadlineStatus.label,
                            style: GtTheme.body(
                              size: 12,
                              weight: FontWeight.w700,
                              color: deadlineColor,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 7),
              Text(
                milestone.name,
                style: GtTheme.display(size: 16.5, height: 1.24),
              ),
              if (milestone.description != null &&
                  milestone.description!.trim().isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  milestone.description!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GtTheme.body(size: 13, color: GtColors.mutedInk),
                ),
              ],
              const SizedBox(height: 7),
              Row(
                children: [
                  Icon(
                    (latestVersion?.isLate ?? false) && showDeadlineStatus
                        ? deadlineIcon
                        : Icons.event_outlined,
                    size: 14,
                    color:
                        (latestVersion?.isLate ?? false) && showDeadlineStatus
                        ? deadlineColor
                        : GtColors.mutedInk,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: dueFormatted,
                            style: GtTheme.body(
                              size: 12.5,
                              color: GtColors.mutedInk,
                              tabular: true,
                            ),
                          ),
                          if ((latestVersion?.isLate ?? false) &&
                              showDeadlineStatus)
                            TextSpan(
                              text: ' · ${milestone.deadlineStatus.label}',
                              style: GtTheme.body(
                                size: 12.5,
                                weight: FontWeight.w700,
                                color: deadlineColor,
                              ),
                            ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (latestVersion != null) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: GtColors.softBlush,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'v${latestVersion!.versionNumber}',
                        style: GtTheme.body(
                          size: 12,
                          weight: FontWeight.w700,
                          color: GtColors.burgundy,
                          tabular: true,
                        ),
                      ),
                    ),
                  ],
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
      ),
    );
  }
}
