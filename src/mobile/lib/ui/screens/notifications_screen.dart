import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_error.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../widgets/gt_states.dart';

/// In-app deadline reminders screen (`GET /notifications`, `POST /notifications/{id}/read`).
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
  bool _unreadOnly = false;
  final Set<String> _markingIds = <String>{};

  Future<void> _markRead(String id) async {
    setState(() => _markingIds.add(id));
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GtColors.offWhite,
      appBar: AppBar(title: const Text('Reminders')),
      body: ListenableBuilder(
        listenable: widget.workspace,
        builder: (context, _) {
          final items = _unreadOnly
              ? widget.workspace.reminders.where((r) => !r.isRead).toList()
              : widget.workspace.reminders;

          return RefreshIndicator(
            color: GtColors.burgundy,
            onRefresh: widget.workspace.refreshReminders,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
              children: [
                Row(
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: !_unreadOnly,
                      selectedColor: GtColors.softBlush,
                      onSelected: (_) => setState(() => _unreadOnly = false),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(
                        'Unread (${widget.workspace.unreadReminderCount})',
                      ),
                      selected: _unreadOnly,
                      selectedColor: GtColors.softBlush,
                      onSelected: (_) => setState(() => _unreadOnly = true),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (items.isEmpty)
                  GtEmptyState(
                    icon: Icons.notifications_none_rounded,
                    title: _unreadOnly
                        ? 'No unread reminders'
                        : 'No deadline reminders',
                    message: 'Due-soon (within 7 days) and overdue task or milestone reminders appear here.',
                  )
                else
                  ...items.map((r) {
                    final busy = _markingIds.contains(r.id);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Container(
                        padding: const EdgeInsets.all(14),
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
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              margin: const EdgeInsets.only(top: 6),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: r.isRead
                                    ? GtColors.mutedBorder
                                    : (r.isOverdue
                                          ? GtColors.supportingRed
                                          : GtColors.burgundy),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  GtStatusChip(
                                    label: r.kindLabel,
                                    foreground: r.isOverdue
                                        ? GtColors.supportingRed
                                        : GtColors.burgundy,
                                    background: r.isOverdue
                                        ? GtColors.errorBg
                                        : GtColors.softBlush,
                                    icon: r.isOverdue
                                        ? Icons.error_outline_rounded
                                        : Icons.schedule_rounded,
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
                                      size: 12,
                                      color: GtColors.mutedInk,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (!r.isRead)
                              TextButton(
                                onPressed: busy ? null : () => _markRead(r.id),
                                child: Text(busy ? '…' : 'Mark read'),
                              ),
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            ),
          );
        },
      ),
    );
  }
}
