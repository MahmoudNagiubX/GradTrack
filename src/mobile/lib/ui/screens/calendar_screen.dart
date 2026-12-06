import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/progress_models.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../widgets/gt_states.dart';
import 'milestone_detail_screen.dart';
import 'task_detail_sheet.dart';

/// Calendar / Timeline tab backed by `GET /teams/{team_id}/calendar`.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({
    super.key,
    required this.session,
    required this.workspace,
  });

  final SessionController session;
  final WorkspaceController workspace;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  String _filter = 'all'; // 'all' | 'milestone' | 'task'

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.session, widget.workspace]),
      builder: (context, _) {
        final team = widget.session.selectedTeam;
        if (team == null) {
          return const GtEmptyState(
            title: 'No active team',
            message: 'Create or join a team to see upcoming deadlines.',
          );
        }

        if (widget.workspace.isLoading &&
            widget.workspace.calendarItems.isEmpty) {
          return const GtLoadingState(message: 'Loading team timeline…');
        }

        final filtered = widget.workspace.calendarItems.where((item) {
          if (_filter == 'milestone') return item is CalendarMilestoneItem;
          if (_filter == 'task') return item is CalendarTaskItem;
          return true;
        }).toList();

        return RefreshIndicator(
          color: GtColors.burgundy,
          onRefresh: widget.workspace.refreshAll,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
            children: [
              Text(
                'TIMELINE',
                style: GtTheme.body(
                  size: 11,
                  weight: FontWeight.w700,
                  color: GtColors.burgundy,
                  letterSpacing: 1.3,
                ),
              ),
              const SizedBox(height: 4),
              Text('Calendar & Deadlines', style: GtTheme.display(size: 24)),
              const SizedBox(height: 4),
              Text(
                'Showing due-dated milestones and tasks over a 90-day window.',
                style: GtTheme.body(size: 13, color: GtColors.mutedInk),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('All'),
                    selected: _filter == 'all',
                    selectedColor: GtColors.softBlush,
                    onSelected: (_) => setState(() => _filter = 'all'),
                  ),
                  ChoiceChip(
                    label: const Text('Milestones'),
                    selected: _filter == 'milestone',
                    selectedColor: GtColors.softBlush,
                    onSelected: (_) => setState(() => _filter = 'milestone'),
                  ),
                  ChoiceChip(
                    label: const Text('Tasks'),
                    selected: _filter == 'task',
                    selectedColor: GtColors.softBlush,
                    onSelected: (_) => setState(() => _filter = 'task'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (filtered.isEmpty)
                const GtEmptyState(
                  icon: Icons.calendar_today_outlined,
                  title: 'No scheduled items',
                  message: 'Due-dated milestones and tasks in this window appear here.',
                )
              else
                ...filtered.map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _CalendarItemCard(
                      item: item,
                      onTap: () {
                        if (item is CalendarMilestoneItem) {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => MilestoneDetailScreen(
                                session: widget.session,
                                workspace: widget.workspace,
                                milestoneId: item.id,
                              ),
                            ),
                          );
                        } else if (item is CalendarTaskItem) {
                          showModalBottomSheet<void>(
                            context: context,
                            isScrollControlled: true,
                            backgroundColor: Colors.transparent,
                            builder: (_) => TaskDetailSheet(
                              session: widget.session,
                              workspace: widget.workspace,
                              taskId: item.id,
                            ),
                          );
                        }
                      },
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _CalendarItemCard extends StatelessWidget {
  const _CalendarItemCard({required this.item, required this.onTap});

  final CalendarItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final local = item.dueAt.toLocal();
    final isMilestone = item is CalendarMilestoneItem;
    final isUrgent =
        isMilestone &&
        (item as CalendarMilestoneItem).deadlineStatus.name == 'overdue';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: GtColors.surfaceWhite,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: GtColors.cardBorder),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                color: isUrgent ? GtColors.errorBg : GtColors.offWhite,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Text(
                    '${local.day}',
                    style: GtTheme.display(
                      size: 18,
                      color: isUrgent ? GtColors.supportingRed : GtColors.ink,
                      tabular: true,
                    ),
                  ),
                  Text(
                    DateFormat('MMM').format(local).toUpperCase(),
                    style: GtTheme.body(
                      size: 10,
                      weight: FontWeight.w700,
                      color: isUrgent
                          ? GtColors.supportingRed
                          : GtColors.mutedInk,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      GtStatusChip(
                        label: isMilestone ? 'Milestone' : 'Task',
                        foreground: isMilestone
                            ? GtColors.burgundy
                            : GtColors.statusNavy,
                        background: isMilestone
                            ? GtColors.softBlush
                            : GtColors.statusBlueBg,
                        icon: isMilestone
                            ? Icons.flag_outlined
                            : Icons.check_box_outlined,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        DateFormat('HH:mm').format(local),
                        style: GtTheme.body(size: 12, color: GtColors.mutedInk),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item.title,
                    style: GtTheme.body(size: 15, weight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: GtColors.mutedInk),
          ],
        ),
      ),
    );
  }
}
