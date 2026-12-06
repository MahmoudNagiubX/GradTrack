import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/motion/gt_motion.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/milestone_models.dart';
import '../../data/models/notification_models.dart';
import '../../data/models/progress_models.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../widgets/gt_animations.dart';
import '../widgets/gt_illustrations.dart';
import '../widgets/gt_logo.dart';
import '../widgets/gt_states.dart';
import 'milestone_detail_screen.dart';
import 'task_detail_sheet.dart';

enum _CalendarMode { month, agenda }

enum _DayMarkerKind { milestone, milestoneOverdue, task, reminder }

sealed class _CalendarEntry {
  const _CalendarEntry();

  DateTime get dueAt;
  String get title;
}

final class _CalendarItemEntry extends _CalendarEntry {
  const _CalendarItemEntry(this.item);

  final CalendarItem item;

  @override
  DateTime get dueAt => item.dueAt;

  @override
  String get title => item.title;
}

final class _CalendarReminderEntry extends _CalendarEntry {
  const _CalendarReminderEntry(this.reminder);

  final ReminderItem reminder;

  @override
  DateTime get dueAt => reminder.dueAt;

  @override
  String get title => reminder.title;
}

/// Calendar / Timeline tab backed by `GET /teams/{team_id}/calendar`
/// and team-scoped reminders.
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
  String _filter = 'all'; // 'all' | 'milestone' | 'task' | 'reminder'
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

  bool _matchesEntryFilter(_CalendarEntry entry) {
    if (_filter == 'milestone') {
      return entry is _CalendarItemEntry && entry.item is CalendarMilestoneItem;
    }
    if (_filter == 'task') {
      return entry is _CalendarItemEntry && entry.item is CalendarTaskItem;
    }
    if (_filter == 'reminder') {
      return entry is _CalendarReminderEntry;
    }
    return true;
  }

  List<_CalendarEntry> _entriesForMonth(
    String teamId,
    DateTime month,
    List<CalendarItem> calendarItems,
  ) {
    final entries = <_CalendarEntry>[
      ...calendarItems.map(_CalendarItemEntry.new),
      ...widget.workspace.reminders
          .where((r) {
            if (r.teamId != teamId) return false;
            final local = r.dueAt.toLocal();
            return local.year == month.year && local.month == month.month;
          })
          .map(_CalendarReminderEntry.new),
    ];
    entries.sort((a, b) => a.dueAt.compareTo(b.dueAt));
    return entries.where(_matchesEntryFilter).toList(growable: false);
  }

  List<_CalendarEntry> _entriesForAgenda(
    String teamId,
    List<CalendarItem> calendarItems,
  ) {
    final entries = <_CalendarEntry>[
      ...calendarItems.map(_CalendarItemEntry.new),
      ...widget.workspace.reminders
          .where((r) => r.teamId == teamId)
          .map(_CalendarReminderEntry.new),
    ];
    entries.sort((a, b) => a.dueAt.compareTo(b.dueAt));
    return entries.where(_matchesEntryFilter).toList(growable: false);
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
        GtTheme.pageRoute<void>(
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
      _openTaskSheet(item.id);
    }
  }

  void _openReminder(ReminderItem reminder) {
    final team = widget.session.selectedTeam;
    if (team == null || reminder.teamId != team.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Item belongs to another team context.')),
      );
      return;
    }
    if (!reminder.isRecognizedSourceKind || reminder.sourceId.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This reminder does not link to a task or milestone.'),
        ),
      );
      return;
    }

    if (reminder.isMilestoneReminder) {
      final exists = widget.workspace.milestones.any(
        (m) => m.id == reminder.sourceId,
      );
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
        GtTheme.pageRoute<void>(
          builder: (_) => MilestoneDetailScreen(
            session: widget.session,
            workspace: widget.workspace,
            milestoneId: reminder.sourceId,
          ),
        ),
      );
      return;
    }

    if (reminder.isTaskReminder) {
      final exists = widget.workspace.tasks.any(
        (t) => t.id == reminder.sourceId,
      );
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
      _openTaskSheet(reminder.sourceId);
    }
  }

  void _openTaskSheet(String taskId) {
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
          taskId: taskId,
        ),
      ),
    );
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

        final monthEntries = _entriesForMonth(
          team.id,
          _focusedMonth,
          widget.workspace.calendarItemsForMonth(_focusedMonth),
        );

        final agendaEntries = _entriesForAgenda(
          team.id,
          widget.workspace.calendarItems,
        );

        final visibleEntries = _mode == _CalendarMode.month
            ? (_selectedDay == null
                  ? monthEntries
                  : monthEntries
                        .where((entry) {
                          final local = entry.dueAt.toLocal();
                          return local.year == _selectedDay!.year &&
                              local.month == _selectedDay!.month &&
                              local.day == _selectedDay!.day;
                        })
                        .toList(growable: false))
            : agendaEntries;

        return Stack(
          children: [
            const Positioned.fill(
              child: GtCanvasBackdrop(variant: GtCanvasVariant.calendar),
            ),
            RefreshIndicator(
              color: GtColors.burgundy,
              onRefresh: _handleRefresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const Positioned(
                        top: -14,
                        left: -18,
                        right: -18,
                        child: GtScreenTrackBackdrop(
                          variant: GtBackdropVariant.calendar,
                          height: 82,
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          GtRiseIn(
                            child: Padding(
                              padding: const EdgeInsets.only(
                                top: 2,
                                bottom: 10,
                              ),
                              child: Text(
                                'Calendar',
                                style: GtTheme.display(size: 24),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  _CalendarModeBar(
                    mode: _mode,
                    onSelect: (m) => setState(() => _mode = m),
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    key: const Key('calendar_filter_scroll'),
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: _CalendarFilterPill(
                            key: const Key('calendar_filter_all'),
                            label: 'All',
                            selected: _filter == 'all',
                            onTap: () => setState(() => _filter = 'all'),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: _CalendarFilterPill(
                            key: const Key('calendar_filter_milestone'),
                            label: 'Milestones',
                            icon: Icons.flag_outlined,
                            selected: _filter == 'milestone',
                            onTap: () => setState(() => _filter = 'milestone'),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: _CalendarFilterPill(
                            key: const Key('calendar_filter_task'),
                            label: 'Tasks',
                            icon: Icons.check_box_outlined,
                            selected: _filter == 'task',
                            onTap: () => setState(() => _filter = 'task'),
                          ),
                        ),
                        _CalendarFilterPill(
                          key: const Key('calendar_filter_reminder'),
                          label: 'Reminders',
                          icon: Icons.notifications_active_outlined,
                          selected: _filter == 'reminder',
                          onTap: () => setState(() => _filter = 'reminder'),
                        ),
                      ],
                    ),
                  ),
                  if (_mode == _CalendarMode.month) ...[
                    const SizedBox(height: 10),
                    GtRiseIn(
                      delay: const Duration(milliseconds: 45),
                      child: _MonthGridCard(
                        focusedMonth: _focusedMonth,
                        isLoading: widget.workspace.isCalendarLoading,
                        selectedDay: _selectedDay,
                        entries: monthEntries,
                        onPrevious: () => _selectMonth(
                          DateTime(_focusedMonth.year, _focusedMonth.month - 1),
                        ),
                        onNext: () => _selectMonth(
                          DateTime(_focusedMonth.year, _focusedMonth.month + 1),
                        ),
                        onToday: _jumpToToday,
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
                    ),
                    if (widget.workspace.calendarError != null) ...[
                      const SizedBox(height: 8),
                      GtErrorBanner(
                        message: widget.workspace.calendarError!,
                        retryLabel: 'Retry month',
                        onRetry: () =>
                            widget.workspace.loadCalendarMonth(_focusedMonth),
                      ),
                    ],
                    if (_selectedDay != null) ...[
                      const SizedBox(height: 10),
                      _SelectedDayHeader(
                        day: _selectedDay!,
                        count: visibleEntries.length,
                        onClear: () => setState(() => _selectedDay = null),
                      ),
                    ] else if (visibleEntries.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        '${visibleEntries.length} ${visibleEntries.length == 1 ? 'item' : 'items'}',
                        style: GtTheme.body(
                          size: 12,
                          weight: FontWeight.w700,
                          color: GtColors.mutedInk,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ],
                  ] else ...[
                    const SizedBox(height: 10),
                    Text(
                      '${visibleEntries.length} ${visibleEntries.length == 1 ? 'item' : 'items'}',
                      style: GtTheme.body(
                        size: 12,
                        weight: FontWeight.w700,
                        color: GtColors.mutedInk,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  AnimatedSwitcher(
                    duration: GtMotion.durationOrZero(
                      context,
                      GtMotion.standardDuration,
                    ),
                    switchInCurve: GtMotion.standard,
                    switchOutCurve: GtMotion.standard,
                    child: visibleEntries.isEmpty
                        ? GtEmptyState(
                            key: ValueKey(
                              'cal_empty_${_mode.name}_${_selectedDay?.toIso8601String() ?? _filter}',
                            ),
                            illustration: const GtEmptyIllustration(
                              kind: GtEmptyArtKind.calendar,
                              size: 78,
                            ),
                            title: _selectedDay != null
                                ? 'Nothing due on this date'
                                : 'No scheduled items',
                            message: _selectedDay != null
                                ? 'Tap another day or show the whole month.'
                                : 'Nothing scheduled here.',
                            actionLabel: _selectedDay != null
                                ? 'Show whole month'
                                : null,
                            onAction: _selectedDay != null
                                ? () => setState(() => _selectedDay = null)
                                : null,
                          )
                        : Column(
                            key: ValueKey(
                              'cal_list_${_mode.name}_${_selectedDay?.toIso8601String() ?? _filter}',
                            ),
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: List.generate(visibleEntries.length, (i) {
                              final entry = visibleEntries[i];
                              final card = Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: switch (entry) {
                                  _CalendarItemEntry(:final item) =>
                                    _CalendarItemCard(
                                      item: item,
                                      assigneeName: item is CalendarTaskItem
                                          ? widget.workspace.memberName(
                                              item.assigneeId,
                                            )
                                          : null,
                                      onTap: () => _openCalendarItem(item),
                                    ),
                                  _CalendarReminderEntry(:final reminder) =>
                                    _CalendarReminderCard(
                                      reminder: reminder,
                                      onTap: () => _openReminder(reminder),
                                    ),
                                },
                              );
                              return i < 4
                                  ? GtRiseIn(
                                      delay: Duration(milliseconds: 35 * i),
                                      offsetY: 8,
                                      child: card,
                                    )
                                  : card;
                            }),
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

class _CalendarModeBar extends StatelessWidget {
  const _CalendarModeBar({required this.mode, required this.onSelect});

  final _CalendarMode mode;
  final ValueChanged<_CalendarMode> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: GtColors.softDivider,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          _CalendarModeSegment(
            key: const Key('calendar_mode_month'),
            label: 'Month',
            icon: Icons.calendar_view_month_rounded,
            selected: mode == _CalendarMode.month,
            onTap: () => onSelect(_CalendarMode.month),
          ),
          _CalendarModeSegment(
            key: const Key('calendar_mode_agenda'),
            label: 'Agenda',
            icon: Icons.view_agenda_outlined,
            selected: mode == _CalendarMode.agenda,
            onTap: () => onSelect(_CalendarMode.agenda),
          ),
        ],
      ),
    );
  }
}

class _CalendarModeSegment extends StatelessWidget {
  const _CalendarModeSegment({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: GtMotion.durationOrZero(context, GtMotion.microDuration),
            height: 34,
            decoration: BoxDecoration(
              color: selected ? GtColors.surfaceWhite : Colors.transparent,
              borderRadius: BorderRadius.circular(11),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: GtColors.ink.withValues(alpha: 0.08),
                        blurRadius: 3,
                        offset: const Offset(0, 1),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected ? GtColors.burgundy : GtColors.mutedInk,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: GtTheme.body(
                    size: 13.5,
                    weight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? GtColors.burgundy : GtColors.mutedInk,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CalendarFilterPill extends StatelessWidget {
  const _CalendarFilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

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
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6.5),
          decoration: BoxDecoration(
            color: selected ? GtColors.softBlush : GtColors.surfaceWhite,
            borderRadius: BorderRadius.circular(GtTheme.radiusPill),
            border: Border.all(
              color: selected ? GtColors.burgundy : GtColors.cardBorder,
              width: selected ? 1.4 : 1.0,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 14,
                  color: selected ? GtColors.burgundy : GtColors.mutedInk,
                ),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: GtTheme.body(
                  size: 12.5,
                  weight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? GtColors.burgundy : GtColors.mutedInk,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectedDayHeader extends StatelessWidget {
  const _SelectedDayHeader({
    required this.day,
    required this.count,
    required this.onClear,
  });

  final DateTime day;
  final int count;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: GtColors.softBlush.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: GtColors.cardBorder),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.event_note_rounded,
            size: 16,
            color: GtColors.burgundy,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${DateFormat('EEE d MMM').format(day)} · $count',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GtTheme.body(
                size: 13,
                weight: FontWeight.w700,
                color: GtColors.ink,
                tabular: true,
              ),
            ),
          ),
          TextButton(
            key: const Key('calendar_clear_day'),
            onPressed: onClear,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              minimumSize: const Size(44, 34),
            ),
            child: const Text('All month'),
          ),
        ],
      ),
    );
  }
}

class _MonthGridCard extends StatelessWidget {
  const _MonthGridCard({
    required this.focusedMonth,
    required this.isLoading,
    required this.selectedDay,
    required this.entries,
    required this.onPrevious,
    required this.onNext,
    required this.onToday,
    required this.onSelectDay,
  });

  final DateTime focusedMonth;
  final bool isLoading;
  final DateTime? selectedDay;
  final List<_CalendarEntry> entries;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onToday;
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

    final dayMarkers = <int, List<_DayMarkerKind>>{};
    for (final entry in entries) {
      final local = entry.dueAt.toLocal();
      if (local.year != focusedMonth.year ||
          local.month != focusedMonth.month) {
        continue;
      }
      final kind = switch (entry) {
        _CalendarItemEntry(:final item) => switch (item) {
          CalendarMilestoneItem m =>
            m.deadlineStatus == DeadlineStatus.overdue
                ? _DayMarkerKind.milestoneOverdue
                : _DayMarkerKind.milestone,
          CalendarTaskItem _ => _DayMarkerKind.task,
        },
        _CalendarReminderEntry _ => _DayMarkerKind.reminder,
      };
      final list = dayMarkers.putIfAbsent(local.day, () => <_DayMarkerKind>[]);
      if (!list.contains(kind) && list.length < 3) {
        list.add(kind);
      }
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 7),
      decoration: BoxDecoration(
        color: GtColors.surfaceWhite,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: GtColors.cardBorder),
      ),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                key: const Key('calendar_prev_month'),
                tooltip: 'Previous month',
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                padding: EdgeInsets.zero,
                onPressed: onPrevious,
                icon: const Icon(Icons.chevron_left_rounded, size: 22),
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
                        style: GtTheme.display(size: 15.5),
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
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(44, 34),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Today'),
              ),
              IconButton(
                key: const Key('calendar_next_month'),
                tooltip: 'Next month',
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                padding: EdgeInsets.zero,
                onPressed: onNext,
                icon: const Icon(Icons.chevron_right_rounded, size: 22),
              ),
            ],
          ),
          Container(height: 1, color: GtColors.softDivider),
          const SizedBox(height: 6),
          Row(
            children: weekdays
                .map(
                  (label) => Expanded(
                    child: Center(
                      child: Text(
                        label,
                        style: GtTheme.body(
                          size: 12,
                          weight: FontWeight.w700,
                          color: GtColors.mutedInk,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(growable: false),
          ),
          const SizedBox(height: 2),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: cellCount,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisExtent: 42,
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
              final markers = dayMarkers[dayNum] ?? const <_DayMarkerKind>[];

              return InkWell(
                key: Key('calendar_day_$dayNum'),
                borderRadius: BorderRadius.circular(10),
                onTap: () => onSelectDay(date),
                child: AnimatedContainer(
                  duration: GtMotion.durationOrZero(
                    context,
                    GtMotion.microDuration,
                  ),
                  margin: const EdgeInsets.all(1.5),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? GtColors.burgundy
                        : (isToday ? GtColors.softBlush : Colors.transparent),
                    borderRadius: BorderRadius.circular(10),
                    border: !isSelected && isToday
                        ? Border.all(color: GtColors.burgundy, width: 1.4)
                        : null,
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
                      SizedBox(
                        height: 5.5,
                        child: markers.isEmpty
                            ? null
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: markers
                                    .map(
                                      (m) => _DayMarkerGlyph(
                                        kind: m,
                                        onSelected: isSelected,
                                      ),
                                    )
                                    .toList(growable: false),
                              ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 4),
          Container(height: 1, color: GtColors.softDivider),
          const SizedBox(height: 6),
          const Wrap(
            spacing: 14,
            runSpacing: 4,
            alignment: WrapAlignment.center,
            children: [
              _LegendItem(kind: _DayMarkerKind.milestone, label: 'Milestone'),
              _LegendItem(kind: _DayMarkerKind.task, label: 'Task'),
              _LegendItem(kind: _DayMarkerKind.reminder, label: 'Reminder'),
            ],
          ),
        ],
      ),
    );
  }
}

class _DayMarkerGlyph extends StatelessWidget {
  const _DayMarkerGlyph({required this.kind, required this.onSelected});

  final _DayMarkerKind kind;
  final bool onSelected;

  @override
  Widget build(BuildContext context) {
    final Color color = onSelected
        ? GtColors.surfaceWhite
        : switch (kind) {
            _DayMarkerKind.milestone => GtColors.burgundy,
            _DayMarkerKind.milestoneOverdue => GtColors.supportingRed,
            _DayMarkerKind.task => GtColors.statusNavy,
            _DayMarkerKind.reminder => GtColors.accentCrimson,
          };

    final isMilestone =
        kind == _DayMarkerKind.milestone ||
        kind == _DayMarkerKind.milestoneOverdue;
    final isReminder = kind == _DayMarkerKind.reminder;

    return Container(
      width: 5.5,
      height: 5.5,
      margin: const EdgeInsets.symmetric(horizontal: 1.2),
      decoration: BoxDecoration(
        color: isReminder ? Colors.transparent : color,
        shape: isMilestone ? BoxShape.rectangle : BoxShape.circle,
        borderRadius: isMilestone ? BorderRadius.circular(1.5) : null,
        border: isReminder ? Border.all(color: color, width: 1.4) : null,
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.kind, required this.label});

  final _DayMarkerKind kind;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _DayMarkerGlyph(kind: kind, onSelected: false),
        const SizedBox(width: 5),
        Text(
          label,
          style: GtTheme.body(
            size: 12,
            weight: FontWeight.w500,
            color: GtColors.mutedInk,
          ),
        ),
      ],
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
    final milestone = item is CalendarMilestoneItem
        ? item as CalendarMilestoneItem
        : null;
    final task = item is CalendarTaskItem ? item as CalendarTaskItem : null;
    final isUrgent =
        milestone != null && milestone.deadlineStatus == DeadlineStatus.overdue;

    final accentColor = isUrgent
        ? GtColors.supportingRed
        : isMilestone
        ? GtColors.burgundy
        : GtColors.statusNavy;
    final dateBoxBg = isUrgent
        ? GtColors.errorBg
        : isMilestone
        ? GtColors.softBlush
        : GtColors.statusBlueBg;
    final dateBoxFg = isUrgent
        ? GtColors.supportingRed
        : isMilestone
        ? GtColors.burgundy
        : GtColors.statusNavy;

    return Material(
      color: GtColors.surfaceWhite,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        key: Key('calendar_item_${item.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: GtColors.cardBorder),
            boxShadow: [
              BoxShadow(
                color: GtColors.ink.withValues(alpha: 0.05),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 3.5,
                  margin: const EdgeInsets.symmetric(vertical: 2),
                  decoration: BoxDecoration(
                    color: accentColor,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 10),
                Center(
                  child: Container(
                    width: 48,
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    decoration: BoxDecoration(
                      color: dateBoxBg,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${local.day}',
                          style: GtTheme.display(
                            size: 17,
                            color: dateBoxFg,
                            tabular: true,
                          ),
                        ),
                        Text(
                          DateFormat('MMM').format(local).toUpperCase(),
                          style: GtTheme.body(
                            size: 11,
                            weight: FontWeight.w700,
                            color: dateBoxFg,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: GtStatusChip(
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
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            DateFormat('HH:mm').format(local),
                            style: GtTheme.body(
                              size: 12.5,
                              weight: FontWeight.w600,
                              color: GtColors.mutedInk,
                              tabular: true,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GtTheme.body(size: 15, weight: FontWeight.w600),
                      ),
                      const SizedBox(height: 5),
                      if (milestone != null)
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              milestone.deadlineStatus == DeadlineStatus.dueSoon
                                  ? '${milestone.reviewStatus.label} · Due soon'
                                  : milestone.reviewStatus.label,
                              style: GtTheme.body(
                                size: 12.5,
                                color: isUrgent
                                    ? GtColors.supportingRed
                                    : GtColors.mutedInk,
                                weight: isUrgent
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                            ),
                            if (isUrgent) const GtLateBadge(label: 'OVERDUE'),
                          ],
                        )
                      else if (task != null)
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            GtPriorityBars.fromTaskPriority(
                              task.priority,
                              showLabel: false,
                            ),
                            Text(
                              task.status.label,
                              style: GtTheme.body(
                                size: 12.5,
                                weight: FontWeight.w600,
                                color: GtColors.mutedInk,
                              ),
                            ),
                            if (assigneeName != null &&
                                assigneeName!.isNotEmpty) ...[
                              GtInitialsAvatar(
                                displayName: assigneeName!,
                                size: 20,
                                background: GtColors.softBlush,
                                foreground: GtColors.burgundy,
                                fontSize: 9.5,
                              ),
                              Text(
                                assigneeName!,
                                style: GtTheme.body(
                                  size: 12.5,
                                  color: GtColors.mutedInk,
                                ),
                              ),
                            ],
                            if (isUrgent) const GtLateBadge(label: 'OVERDUE'),
                          ],
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                const Center(
                  child: Icon(
                    Icons.chevron_right_rounded,
                    color: GtColors.mutedInk,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CalendarReminderCard extends StatelessWidget {
  const _CalendarReminderCard({required this.reminder, required this.onTap});

  final ReminderItem reminder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final local = reminder.dueAt.toLocal();
    final isOverdue = reminder.isOverdue;
    final accentColor = isOverdue
        ? GtColors.supportingRed
        : GtColors.accentCrimson;
    final badgeBg = isOverdue ? GtColors.errorBg : GtColors.softBlush;
    final badgeFg = isOverdue ? GtColors.supportingRed : GtColors.roseChipInk;

    return Material(
      color: GtColors.surfaceWhite,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        key: Key('calendar_reminder_${reminder.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: reminder.isRead
                  ? GtColors.cardBorder
                  : accentColor.withValues(alpha: 0.35),
            ),
            boxShadow: [
              BoxShadow(
                color: GtColors.ink.withValues(alpha: 0.05),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 3.5,
                  margin: const EdgeInsets.symmetric(vertical: 2),
                  decoration: BoxDecoration(
                    color: accentColor,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 10),
                Center(
                  child: Container(
                    width: 48,
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${local.day}',
                          style: GtTheme.display(
                            size: 17,
                            color: badgeFg,
                            tabular: true,
                          ),
                        ),
                        Text(
                          DateFormat('MMM').format(local).toUpperCase(),
                          style: GtTheme.body(
                            size: 11,
                            weight: FontWeight.w700,
                            color: badgeFg,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                GtStatusChip(
                                  label: reminder.kindLabel,
                                  foreground: badgeFg,
                                  background: badgeBg,
                                  icon: Icons.notifications_active_outlined,
                                ),
                                if (!reminder.isRead)
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: accentColor,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            DateFormat('HH:mm').format(local),
                            style: GtTheme.body(
                              size: 12.5,
                              weight: FontWeight.w600,
                              color: GtColors.mutedInk,
                              tabular: true,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        reminder.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: GtTheme.body(size: 15, weight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                const Center(
                  child: Icon(
                    Icons.chevron_right_rounded,
                    color: GtColors.mutedInk,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
