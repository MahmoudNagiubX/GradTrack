import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/milestone_models.dart';
import '../../data/models/progress_models.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../widgets/gt_logo.dart';
import '../widgets/gt_states.dart';
import 'milestone_detail_screen.dart';
import 'task_detail_sheet.dart';

enum _CalendarMode { month, agenda }

/// Calendar / Timeline tab backed by `GET /teams/{team_id}/calendar`
/// (`ms_cal_month.dc.html`, `ms_cal_agenda.dc.html`).
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({
    super.key,
    required this.session,
    required this.workspace,
    @visibleForTesting this.initialMonth,
  });

  final SessionController session;
  final WorkspaceController workspace;
  final DateTime? initialMonth;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  _CalendarMode _mode = _CalendarMode.month;
  String _filter = 'all'; // 'all' | 'milestone' | 'task'
  late DateTime _focusedMonth;
  DateTime? _selectedDay;
  String? _ensuredTeamId;
  DateTime? _ensuredMonth;

  @override
  void initState() {
    super.initState();
    final now = widget.initialMonth ?? DateTime.now();
    _focusedMonth = DateTime(now.year, now.month);
    _scheduleEnsureFocusedMonthIfNeeded();
  }

  void _scheduleEnsureFocusedMonthIfNeeded() {
    final team = widget.session.selectedTeam;
    if (team == null) return;
    if (widget.workspace.isLoading || widget.workspace.isCalendarLoading) {
      return;
    }
    final normalized = DateTime(_focusedMonth.year, _focusedMonth.month);
    if (widget.workspace.coversCalendarMonth(normalized)) {
      _ensuredTeamId = team.id;
      _ensuredMonth = normalized;
      return;
    }
    if (_ensuredTeamId == team.id && _ensuredMonth == normalized) {
      return;
    }
    _ensuredTeamId = team.id;
    _ensuredMonth = normalized;
    final expectedTeamId = team.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final currentTeam = widget.session.selectedTeam;
      if (currentTeam == null || currentTeam.id != expectedTeamId) return;
      final focused = DateTime(_focusedMonth.year, _focusedMonth.month);
      if (focused != normalized) return;
      if (widget.workspace.coversCalendarMonth(focused) ||
          widget.workspace.isLoading ||
          widget.workspace.isCalendarLoading) {
        return;
      }
      widget.workspace.loadCalendarMonth(focused);
    });
  }

  void _selectMonth(DateTime targetMonth) {
    final normalized = DateTime(targetMonth.year, targetMonth.month);
    setState(() {
      _focusedMonth = normalized;
      _selectedDay = null;
      _ensuredTeamId = widget.session.selectedTeam?.id;
      _ensuredMonth = normalized;
    });
    widget.workspace.loadCalendarMonth(normalized);
  }

  void _jumpToToday() {
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);
    setState(() {
      _focusedMonth = currentMonth;
      _selectedDay = DateTime(now.year, now.month, now.day);
      _ensuredTeamId = widget.session.selectedTeam?.id;
      _ensuredMonth = currentMonth;
    });
    if (!widget.workspace.coversCalendarMonth(currentMonth)) {
      widget.workspace.loadCalendarMonth(currentMonth);
    }
  }

  Future<void> _handleRefresh() async {
    await widget.workspace.refreshAll();
    if (!mounted) return;
    final normalized = DateTime(_focusedMonth.year, _focusedMonth.month);
    _ensuredTeamId = widget.session.selectedTeam?.id;
    _ensuredMonth = normalized;
    if (!widget.workspace.coversCalendarMonth(normalized)) {
      await widget.workspace.loadCalendarMonth(normalized);
    }
  }

  bool _matchesFilter(CalendarItem item) {
    if (_filter == 'milestone') return item is CalendarMilestoneItem;
    if (_filter == 'task') return item is CalendarTaskItem;
    return true;
  }

  void _openCalendarItem(CalendarItem item) {
    final team = widget.session.selectedTeam;
    if (team == null || item.teamId != team.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Item belongs to another team context.')),
      );
      return;
    }

    if (item is CalendarMilestoneItem) {
      final exists = widget.workspace.milestones.any((m) => m.id == item.id);
      if (!exists) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Milestone details are unavailable. Pull down to refresh.',
            ),
          ),
        );
        return;
      }
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MilestoneDetailScreen(
            session: widget.session,
            workspace: widget.workspace,
            milestoneId: item.id,
          ),
        ),
      );
      return;
    }

    if (item is CalendarTaskItem) {
      final exists = widget.workspace.tasks.any((t) => t.id == item.id);
      if (!exists) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Task details are unavailable. Pull down to refresh.',
            ),
          ),
        );
        return;
      }
      showModalBottomSheet<void>(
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
            taskId: item.id,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.session, widget.workspace]),
      builder: (context, _) {
        final team = widget.session.selectedTeam;
        if (team == null) {
          _ensuredTeamId = null;
          _ensuredMonth = null;
          return const GtEmptyState(
            title: 'No active team',
            message: 'Create or join a team to see upcoming deadlines.',
          );
        }

        _scheduleEnsureFocusedMonthIfNeeded();

        if (widget.workspace.isLoading &&
            widget.workspace.calendarItems.isEmpty &&
            !widget.workspace.isCalendarLoading) {
          return const GtLoadingState(message: 'Loading team timeline…');
        }

        final monthItems = widget.workspace
            .calendarItemsForMonth(_focusedMonth)
            .where(_matchesFilter)
            .toList(growable: false);

        final agendaItems = widget.workspace.calendarItems
            .where(_matchesFilter)
            .toList(growable: false);

        final visibleItems = _mode == _CalendarMode.month
            ? (_selectedDay == null
                  ? monthItems
                  : monthItems
                        .where((item) {
                          final local = item.dueAt.toLocal();
                          return local.year == _selectedDay!.year &&
                              local.month == _selectedDay!.month &&
                              local.day == _selectedDay!.day;
                        })
                        .toList(growable: false))
            : agendaItems;

        return RefreshIndicator(
          color: GtColors.burgundy,
          onRefresh: _handleRefresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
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
                      Text(
                        'Calendar & Deadlines',
                        style: GtTheme.display(size: 24),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      ChoiceChip(
                        key: const Key('calendar_mode_month'),
                        label: const Text('Month'),
                        selected: _mode == _CalendarMode.month,
                        selectedColor: GtColors.softBlush,
                        onSelected: (_) =>
                            setState(() => _mode = _CalendarMode.month),
                      ),
                      ChoiceChip(
                        key: const Key('calendar_mode_agenda'),
                        label: const Text('Agenda'),
                        selected: _mode == _CalendarMode.agenda,
                        selectedColor: GtColors.softBlush,
                        onSelected: (_) =>
                            setState(() => _mode = _CalendarMode.agenda),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    key: const Key('calendar_filter_all'),
                    label: const Text('All'),
                    selected: _filter == 'all',
                    selectedColor: GtColors.softBlush,
                    onSelected: (_) => setState(() => _filter = 'all'),
                  ),
                  ChoiceChip(
                    key: const Key('calendar_filter_milestone'),
                    label: const Text('Milestones'),
                    selected: _filter == 'milestone',
                    selectedColor: GtColors.softBlush,
                    onSelected: (_) => setState(() => _filter = 'milestone'),
                  ),
                  ChoiceChip(
                    key: const Key('calendar_filter_task'),
                    label: const Text('Tasks'),
                    selected: _filter == 'task',
                    selectedColor: GtColors.softBlush,
                    onSelected: (_) => setState(() => _filter = 'task'),
                  ),
                ],
              ),
              if (_mode == _CalendarMode.month) ...[
                const SizedBox(height: 14),
                _MonthNavigationHeader(
                  focusedMonth: _focusedMonth,
                  isLoading: widget.workspace.isCalendarLoading,
                  onPrevious: () => _selectMonth(
                    DateTime(_focusedMonth.year, _focusedMonth.month - 1),
                  ),
                  onNext: () => _selectMonth(
                    DateTime(_focusedMonth.year, _focusedMonth.month + 1),
                  ),
                  onToday: _jumpToToday,
                ),
                const SizedBox(height: 10),
                _MonthGridCard(
                  focusedMonth: _focusedMonth,
                  selectedDay: _selectedDay,
                  items: monthItems,
                  onSelectDay: (day) {
                    setState(() {
                      if (_selectedDay != null &&
                          _selectedDay!.year == day.year &&
                          _selectedDay!.month == day.month &&
                          _selectedDay!.day == day.day) {
                        _selectedDay = null;
                      } else {
                        _selectedDay = day;
                      }
                    });
                  },
                ),
                if (widget.workspace.calendarError != null) ...[
                  const SizedBox(height: 10),
                  GtErrorBanner(message: widget.workspace.calendarError!),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () =>
                          widget.workspace.loadCalendarMonth(_focusedMonth),
                      child: const Text('Retry month'),
                    ),
                  ),
                ],
                if (_selectedDay != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Due on ${DateFormat('EEE d MMM yyyy').format(_selectedDay!)} (${visibleItems.length})',
                          style: GtTheme.body(
                            size: 13,
                            weight: FontWeight.w700,
                            color: GtColors.mutedInk,
                          ),
                        ),
                      ),
                      TextButton(
                        key: const Key('calendar_clear_day'),
                        onPressed: () => setState(() => _selectedDay = null),
                        child: const Text('Show whole month'),
                      ),
                    ],
                  ),
                ],
              ] else ...[
                const SizedBox(height: 8),
                Text(
                  'Showing due-dated milestones and tasks in your team window.',
                  style: GtTheme.body(size: 13, color: GtColors.mutedInk),
                ),
              ],
              const SizedBox(height: 14),
              if (visibleItems.isEmpty)
                GtEmptyState(
                  icon: Icons.calendar_today_outlined,
                  title: _selectedDay != null
                      ? 'Nothing due on this date'
                      : 'No scheduled items',
                  message: _selectedDay != null
                      ? 'Tap another day or show the whole month.'
                      : 'Due-dated milestones and tasks in this window appear here.',
                  actionLabel: _selectedDay != null ? 'Show whole month' : null,
                  onAction: _selectedDay != null
                      ? () => setState(() => _selectedDay = null)
                      : null,
                )
              else
                ...visibleItems.map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _CalendarItemCard(
                      item: item,
                      assigneeName: item is CalendarTaskItem
                          ? widget.workspace.memberName(item.assigneeId)
                          : null,
                      onTap: () => _openCalendarItem(item),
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

class _MonthNavigationHeader extends StatelessWidget {
  const _MonthNavigationHeader({
    required this.focusedMonth,
    required this.isLoading,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
  });

  final DateTime focusedMonth;
  final bool isLoading;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: GtColors.surfaceWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: GtColors.cardBorder),
      ),
      child: Row(
        children: [
          IconButton(
            key: const Key('calendar_prev_month'),
            tooltip: 'Previous month',
            onPressed: onPrevious,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    DateFormat('MMMM yyyy').format(focusedMonth),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GtTheme.display(size: 16),
                  ),
                ),
                if (isLoading) ...[
                  const SizedBox(width: 8),
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: GtRingSpinner(size: 14),
                  ),
                ],
              ],
            ),
          ),
          TextButton(
            key: const Key('calendar_today_button'),
            onPressed: onToday,
            child: const Text('Today'),
          ),
          IconButton(
            key: const Key('calendar_next_month'),
            tooltip: 'Next month',
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

class _MonthGridCard extends StatelessWidget {
  const _MonthGridCard({
    required this.focusedMonth,
    required this.selectedDay,
    required this.items,
    required this.onSelectDay,
  });

  final DateTime focusedMonth;
  final DateTime? selectedDay;
  final List<CalendarItem> items;
  final ValueChanged<DateTime> onSelectDay;

  @override
  Widget build(BuildContext context) {
    const weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final firstDay = DateTime(focusedMonth.year, focusedMonth.month, 1);
    final leadingBlank = firstDay.weekday - 1;
    final daysInMonth = DateTime(
      focusedMonth.year,
      focusedMonth.month + 1,
      0,
    ).day;
    final cellCount = ((leadingBlank + daysInMonth + 6) ~/ 7) * 7;
    final today = DateTime.now();

    final dayMarkers = <int, List<Color>>{};
    for (final item in items) {
      final local = item.dueAt.toLocal();
      if (local.year != focusedMonth.year ||
          local.month != focusedMonth.month) {
        continue;
      }
      final color = switch (item) {
        CalendarMilestoneItem m =>
          m.deadlineStatus == DeadlineStatus.overdue
              ? GtColors.supportingRed
              : GtColors.burgundy,
        CalendarTaskItem _ => GtColors.statusNavy,
      };
      final list = dayMarkers.putIfAbsent(local.day, () => <Color>[]);
      if (!list.contains(color) && list.length < 3) {
        list.add(color);
      }
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
      decoration: BoxDecoration(
        color: GtColors.surfaceWhite,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: GtColors.cardBorder),
      ),
      child: Column(
        children: [
          Row(
            children: weekdays
                .map(
                  (label) => Expanded(
                    child: Center(
                      child: Text(
                        label,
                        style: GtTheme.body(
                          size: 11,
                          weight: FontWeight.w700,
                          color: GtColors.mutedInk,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(growable: false),
          ),
          const SizedBox(height: 6),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: cellCount,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              childAspectRatio: 1.0,
            ),
            itemBuilder: (context, index) {
              final dayNum = index - leadingBlank + 1;
              if (dayNum < 1 || dayNum > daysInMonth) {
                return const SizedBox.shrink();
              }
              final date = DateTime(
                focusedMonth.year,
                focusedMonth.month,
                dayNum,
              );
              final isSelected =
                  selectedDay != null &&
                  selectedDay!.year == date.year &&
                  selectedDay!.month == date.month &&
                  selectedDay!.day == date.day;
              final isToday =
                  today.year == date.year &&
                  today.month == date.month &&
                  today.day == date.day;
              final dots = dayMarkers[dayNum] ?? const [];

              return InkWell(
                key: Key('calendar_day_$dayNum'),
                borderRadius: BorderRadius.circular(10),
                onTap: () => onSelectDay(date),
                child: Container(
                  margin: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? GtColors.burgundy
                        : (isToday ? GtColors.softBlush : Colors.transparent),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$dayNum',
                        style: GtTheme.body(
                          size: 13,
                          weight: isSelected || isToday
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: isSelected
                              ? GtColors.surfaceWhite
                              : (isToday ? GtColors.burgundy : GtColors.ink),
                          tabular: true,
                        ),
                      ),
                      const SizedBox(height: 2),
                      if (dots.isNotEmpty)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: dots
                              .map(
                                (c) => Container(
                                  width: 5,
                                  height: 5,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? GtColors.surfaceWhite
                                        : c,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              )
                              .toList(growable: false),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _CalendarItemCard extends StatelessWidget {
  const _CalendarItemCard({
    required this.item,
    required this.onTap,
    this.assigneeName,
  });

  final CalendarItem item;
  final VoidCallback onTap;
  final String? assigneeName;

  @override
  Widget build(BuildContext context) {
    final local = item.dueAt.toLocal();
    final isMilestone = item is CalendarMilestoneItem;
    final isUrgent =
        isMilestone &&
        (item as CalendarMilestoneItem).deadlineStatus ==
            DeadlineStatus.overdue;

    return Material(
      color: GtColors.surfaceWhite,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        key: Key('calendar_item_${item.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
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
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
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
                        if (isUrgent) const GtLateBadge(label: 'OVERDUE'),
                        Text(
                          DateFormat('HH:mm').format(local),
                          style: GtTheme.body(
                            size: 12,
                            color: GtColors.mutedInk,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.title,
                      style: GtTheme.body(size: 15, weight: FontWeight.w600),
                    ),
                    if (assigneeName != null && assigneeName!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        assigneeName!,
                        style: GtTheme.body(size: 12, color: GtColors.mutedInk),
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: GtColors.mutedInk),
            ],
          ),
        ),
      ),
    );
  }
}
