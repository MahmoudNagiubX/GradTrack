import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_error.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/notification_models.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../widgets/gt_illustrations.dart';
import '../widgets/gt_states.dart';
import 'milestone_detail_screen.dart';
import 'task_detail_sheet.dart';

enum _NotificationFilter { all, unread, read }

/// In-app deadline reminders screen (`GET /notifications`, `POST /notifications/{id}/read`,
/// `ms_notifs.dc.html`).
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    required this.session,
    required this.workspace,
  });

  final SessionController session;
  final WorkspaceController workspace;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  _NotificationFilter _filter = _NotificationFilter.all;
  final Set<String> _markingIds = <String>{};
  String? _errorBanner;

  Future<void> _refresh() async {
    setState(() => _errorBanner = null);
    try {
      await widget.workspace.refreshReminders();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _errorBanner = e.message);
    }
  }

  Future<void> _markRead(String id) async {
    if (_markingIds.contains(id)) return;
    setState(() {
      _markingIds.add(id);
      _errorBanner = null;
    });
    try {
      await widget.workspace.markReminderRead(id);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _markingIds.remove(id));
    }
  }

  bool _hasLocalTarget(ReminderItem r) {
    final team = widget.session.selectedTeam;
    if (team == null || r.teamId != team.id) return false;
    if (!r.isRecognizedSourceKind || r.sourceId.trim().isEmpty) return false;
    if (r.isMilestoneReminder) {
      return widget.workspace.milestones.any((m) => m.id == r.sourceId);
    }
    if (r.isTaskReminder) {
      return widget.workspace.tasks.any((t) => t.id == r.sourceId);
    }
    return false;
  }

  void _openReminder(ReminderItem r) {
    if (!r.isRecognizedSourceKind || r.sourceId.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This reminder does not link to a task or milestone.'),
        ),
      );
      return;
    }

    final team = widget.session.selectedTeam;
    if (team == null || r.teamId != team.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Switch to that reminder\'s team to open it.'),
        ),
      );
      return;
    }

    if (r.isMilestoneReminder) {
      final exists = widget.workspace.milestones.any((m) => m.id == r.sourceId);
      if (!exists) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Linked milestone is no longer available.'),
          ),
        );
        return;
      }
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MilestoneDetailScreen(
            session: widget.session,
            workspace: widget.workspace,
            milestoneId: r.sourceId,
          ),
        ),
      );
      return;
    }

    if (r.isTaskReminder) {
      final exists = widget.workspace.tasks.any((t) => t.id == r.sourceId);
      if (!exists) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Linked task is no longer available.')),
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
            taskId: r.sourceId,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GtColors.offWhite,
      appBar: AppBar(title: const Text('Reminders')),
      body: ListenableBuilder(
        listenable: Listenable.merge([widget.session, widget.workspace]),
        builder: (context, _) {
          final all = widget.workspace.reminders;
          final items = switch (_filter) {
            _NotificationFilter.all => all,
            _NotificationFilter.unread =>
              all.where((r) => !r.isRead).toList(growable: false),
            _NotificationFilter.read =>
              all.where((r) => r.isRead).toList(growable: false),
          };
          final readCount = all.where((r) => r.isRead).length;

          return Stack(
            children: [
              const Positioned.fill(
                child: GtCanvasBackdrop(variant: GtCanvasVariant.reminders),
              ),
              RefreshIndicator(
                color: GtColors.burgundy,
                onRefresh: _refresh,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          key: const Key('notif_filter_all'),
                          label: Text('All (${all.length})'),
                          selected: _filter == _NotificationFilter.all,
                          selectedColor: GtColors.softBlush,
                          onSelected: (_) =>
                              setState(() => _filter = _NotificationFilter.all),
                        ),
                        ChoiceChip(
                          key: const Key('notif_filter_unread'),
                          label: Text(
                            'Unread (${widget.workspace.unreadReminderCount})',
                          ),
                          selected: _filter == _NotificationFilter.unread,
                          selectedColor: GtColors.softBlush,
                          onSelected: (_) => setState(
                            () => _filter = _NotificationFilter.unread,
                          ),
                        ),
                        ChoiceChip(
                          key: const Key('notif_filter_read'),
                          label: Text('Read ($readCount)'),
                          selected: _filter == _NotificationFilter.read,
                          selectedColor: GtColors.softBlush,
                          onSelected: (_) => setState(
                            () => _filter = _NotificationFilter.read,
                          ),
                        ),
                      ],
                    ),
                    if (_errorBanner != null) ...[
                      const SizedBox(height: 12),
                      GtErrorBanner(message: _errorBanner!),
                    ],
                    const SizedBox(height: 14),
                    if (items.isEmpty)
                      GtEmptyState(
                        artKind: GtEmptyArtKind.notifications,
                        title: switch (_filter) {
                          _NotificationFilter.all => 'No deadline reminders',
                          _NotificationFilter.unread => 'No unread reminders',
                          _NotificationFilter.read => 'No read reminders yet',
                        },
                        message: 'Upcoming (within 7 days) and overdue reminders appear here.',
                      )
                    else
                      ...items.map((r) {
                        final busy = _markingIds.contains(r.id);
                        final canNavigate = _hasLocalTarget(r);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Container(
                            decoration: BoxDecoration(
                              color: r.isRead
                                  ? GtColors.completedRowBg
                                  : GtColors.surfaceWhite,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: r.isRead
                                    ? GtColors.softDivider
                                    : GtColors.cardBorder,
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: Material(
                                    type: MaterialType.transparency,
                                    borderRadius: BorderRadius.circular(18),
                                    child: InkWell(
                                      key: Key('notif_card_${r.id}'),
                                      borderRadius: BorderRadius.circular(18),
                                      onTap: () => _openReminder(r),
                                      child: Padding(
                                        padding: const EdgeInsets.all(14),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Container(
                                              width: 10,
                                              height: 10,
                                              margin: const EdgeInsets.only(
                                                top: 6,
                                              ),
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: r.isRead
                                                    ? GtColors.mutedBorder
                                                    : (r.isOverdue
                                                          ? GtColors
                                                                .supportingRed
                                                          : GtColors.burgundy),
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  GtStatusChip(
                                                    label: r.kindLabel,
                                                    foreground: r.isOverdue
                                                        ? GtColors.supportingRed
                                                        : (r.isRecognizedSourceKind
                                                              ? GtColors
                                                                    .burgundy
                                                              : GtColors
                                                                    .mutedInk),
                                                    background: r.isOverdue
                                                        ? GtColors.errorBg
                                                        : (r.isRecognizedSourceKind
                                                              ? GtColors
                                                                    .softBlush
                                                              : GtColors
                                                                    .softDivider),
                                                    icon: r.isOverdue
                                                        ? Icons
                                                              .error_outline_rounded
                                                        : Icons
                                                              .schedule_rounded,
                                                  ),
                                                  const SizedBox(height: 6),
                                                  Text(
                                                    r.title,
                                                    style: GtTheme.body(
                                                      size: 15,
                                                      weight: FontWeight.w600,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    'Due ${DateFormat('EEE d MMM · HH:mm').format(r.dueAt.toLocal())}',
                                                    style: GtTheme.body(
                                                      size: 12.5,
                                                      color: GtColors.mutedInk,
                                                    ),
                                                  ),
                                                  if (r.isRead &&
                                                      r.readAt != null) ...[
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      'Read ${DateFormat('d MMM · HH:mm').format(r.readAt!.toLocal())}',
                                                      style: GtTheme.body(
                                                        size: 12,
                                                        color:
                                                            GtColors.mutedInk,
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                            if (r.isRead && canNavigate)
                                              const Padding(
                                                padding: EdgeInsets.only(
                                                  top: 10,
                                                ),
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
                                ),
                                if (!r.isRead)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: TextButton(
                                      key: Key('notif_mark_read_${r.id}'),
                                      onPressed: busy
                                          ? null
                                          : () => _markRead(r.id),
                                      child: Text(busy ? '…' : 'Mark read'),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
