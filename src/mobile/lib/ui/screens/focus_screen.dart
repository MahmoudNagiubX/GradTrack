import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_error.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/focus_models.dart';
import '../../data/models/task_models.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../widgets/gt_illustrations.dart';
import '../widgets/gt_logo.dart';
import '../widgets/gt_states.dart';

/// Focus Sessions screen (`POST /focus-sessions`, `/pause`, `/resume`, `/finish`, `GET /focus-sessions`).
class FocusScreen extends StatefulWidget {
  const FocusScreen({
    super.key,
    required this.session,
    required this.workspace,
    this.initialTaskId,
  });

  final SessionController session;
  final WorkspaceController workspace;
  final String? initialTaskId;

  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> {
  Timer? _ticker;
  String? _selectedTaskId;
  bool _actionBusy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedTaskId = widget.initialTaskId;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted &&
          widget.workspace.activeFocusSessions.any(
            (s) => s.state == FocusSessionState.running,
          )) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() => _error = null);
    try {
      await widget.workspace.refreshFocusSessions();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    }
  }

  Future<void> _runAction(Future<void> Function() action) async {
    if (_actionBusy) return;
    setState(() {
      _actionBusy = true;
      _error = null;
    });
    try {
      await action();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  Future<void> _openStartAnotherSheet(List<TaskItem> openTasks) async {
    String? sheetTaskId = openTasks.any((t) => t.id == _selectedTaskId)
        ? _selectedTaskId
        : null;
    bool starting = false;
    String? sheetError;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: GtColors.surfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  20,
                  20,
                  24 + MediaQuery.of(context).viewInsets.bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Start another focus session',
                      style: GtTheme.display(size: 20),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Run multiple focus timers when switching tasks.',
                      style: GtTheme.body(size: 13, color: GtColors.mutedInk),
                    ),
                    if (sheetError != null) ...[
                      const SizedBox(height: 12),
                      GtErrorBanner(message: sheetError!),
                    ],
                    if (openTasks.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String?>(
                        isExpanded: true,
                        initialValue: sheetTaskId,
                        decoration: const InputDecoration(
                          labelText: 'Link to a team task (optional)',
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('No linked task'),
                          ),
                          ...openTasks.map(
                            (t) => DropdownMenuItem<String?>(
                              value: t.id,
                              child: Text(
                                t.title,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (v) => setSheetState(() => sheetTaskId = v),
                      ),
                    ],
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: starting
                            ? null
                            : () async {
                                setSheetState(() {
                                  starting = true;
                                  sheetError = null;
                                });
                                try {
                                  await widget.workspace.startFocusSession(
                                    taskId: sheetTaskId,
                                  );
                                  if (context.mounted) Navigator.pop(context);
                                } on ApiException catch (e) {
                                  if (context.mounted) {
                                    setSheetState(() => sheetError = e.message);
                                  }
                                } finally {
                                  if (context.mounted) {
                                    setSheetState(() => starting = false);
                                  }
                                }
                              },
                        child: starting
                            ? const GtRingSpinner(
                                size: 20,
                                color: GtColors.surfaceWhite,
                              )
                            : const Text('Start session'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  String _formatDuration(Duration d) {
    final hours = d.inHours;
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:$minutes:$seconds';
    }
    return '$minutes:$seconds';
  }

  String? _taskTitle(String? taskId) {
    if (taskId == null) return null;
    for (final t in widget.workspace.tasks) {
      if (t.id == taskId) return t.title;
    }
    return 'Task';
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.workspace,
      builder: (context, _) {
        final activeSessions = widget.workspace.activeFocusSessions;
        final active = widget.workspace.activeFocusSession;
        final history = widget.workspace.focusSessions;
        final openTasks = widget.workspace.tasks
            .where((t) => !t.isDone)
            .toList();
        final nowUtc = DateTime.now().toUtc();

        return Scaffold(
          backgroundColor: GtColors.offWhite,
          appBar: AppBar(title: const Text('Focus session')),
          body: Stack(
            children: [
              const Positioned.fill(
                child: GtCanvasBackdrop(variant: GtCanvasVariant.focus),
              ),
              RefreshIndicator(
                color: GtColors.burgundy,
                onRefresh: _refresh,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
                  children: [
                    if (_error != null) ...[
                      GtErrorBanner(message: _error!),
                      const SizedBox(height: 12),
                    ],
                    GtFeatureCard(
                      borderRadius: 24,
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        children: [
                          Text(
                            active == null
                                ? 'READY TO FOCUS'
                                : active.state == FocusSessionState.running
                                ? 'SESSION RUNNING'
                                : 'SESSION PAUSED',
                            style: GtTheme.body(
                              size: 12,
                              weight: FontWeight.w700,
                              color: GtColors.roseText,
                              letterSpacing: 1.4,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            active == null
                                ? '00:00'
                                : _formatDuration(
                                    active.currentActiveDuration(nowUtc),
                                  ),
                            style: GtTheme.display(
                              size: 48,
                              color: GtColors.surfaceWhite,
                              tabular: true,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            active != null
                                ? (_taskTitle(active.taskId) ??
                                      'Unlinked focus session')
                                : 'Paused time is excluded automatically.',
                            textAlign: TextAlign.center,
                            style: GtTheme.body(
                              size: 13,
                              color: GtColors.roseText,
                            ),
                          ),
                          const SizedBox(height: 20),
                          if (active == null) ...[
                            if (openTasks.isNotEmpty) ...[
                              DropdownButtonFormField<String?>(
                                isExpanded: true,
                                initialValue:
                                    openTasks.any(
                                      (t) => t.id == _selectedTaskId,
                                    )
                                    ? _selectedTaskId
                                    : null,
                                dropdownColor: GtColors.surfaceWhite,
                                decoration: const InputDecoration(
                                  fillColor: GtColors.surfaceWhite,
                                  filled: true,
                                  hintText: 'Link to a team task (optional)',
                                ),
                                items: [
                                  const DropdownMenuItem<String?>(
                                    value: null,
                                    child: Text('No linked task'),
                                  ),
                                  ...openTasks.map(
                                    (t) => DropdownMenuItem<String?>(
                                      value: t.id,
                                      child: Text(
                                        t.title,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ),
                                ],
                                onChanged: (v) =>
                                    setState(() => _selectedTaskId = v),
                              ),
                              const SizedBox(height: 14),
                            ],
                            SizedBox(
                              width: double.infinity,
                              height: 52,
                              child: FilledButton(
                                key: const Key('focus_start_button'),
                                onPressed: _actionBusy
                                    ? null
                                    : () => _runAction(
                                        () =>
                                            widget.workspace.startFocusSession(
                                              taskId: _selectedTaskId,
                                            ),
                                      ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: GtColors.offWhite,
                                  foregroundColor: GtColors.burgundy,
                                ),
                                child: _actionBusy
                                    ? const GtRingSpinner(
                                        size: 20,
                                        color: GtColors.burgundy,
                                      )
                                    : const Text('Start focus session'),
                              ),
                            ),
                          ] else ...[
                            Row(
                              children: [
                                Expanded(
                                  child: SizedBox(
                                    height: 50,
                                    child: FilledButton(
                                      onPressed: _actionBusy
                                          ? null
                                          : () => _runAction(() async {
                                              if (active.state ==
                                                  FocusSessionState.running) {
                                                await widget.workspace
                                                    .pauseFocusSession(
                                                      active.id,
                                                    );
                                              } else {
                                                await widget.workspace
                                                    .resumeFocusSession(
                                                      active.id,
                                                    );
                                              }
                                            }),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: GtColors.offWhite,
                                        foregroundColor: GtColors.burgundy,
                                      ),
                                      child: Text(
                                        active.state ==
                                                FocusSessionState.running
                                            ? 'Pause'
                                            : 'Resume',
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: SizedBox(
                                    height: 50,
                                    child: OutlinedButton(
                                      onPressed: _actionBusy
                                          ? null
                                          : () => _runAction(
                                              () => widget.workspace
                                                  .finishFocusSession(
                                                    active.id,
                                                  ),
                                            ),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: GtColors.surfaceWhite,
                                        side: BorderSide(
                                          color: GtColors.offWhite.withValues(
                                            alpha: 0.6,
                                          ),
                                          width: 1.5,
                                        ),
                                      ),
                                      child: const Text('Finish'),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (activeSessions.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'ACTIVE SESSIONS (${activeSessions.length})',
                              style: GtTheme.body(
                                size: 12,
                                weight: FontWeight.w700,
                                color: GtColors.mutedInk,
                                letterSpacing: 1.2,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _actionBusy
                                ? null
                                : () => _openStartAnotherSheet(openTasks),
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text('Start another'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ...activeSessions.map((s) {
                        final isSelected = active?.id == s.id;
                        final dur = _formatDuration(
                          s.currentActiveDuration(nowUtc),
                        );
                        final taskTitle = _taskTitle(s.taskId);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: InkWell(
                            key: Key('active_focus_card_${s.id}'),
                            onTap: () =>
                                widget.workspace.selectFocusSession(s.id),
                            borderRadius: BorderRadius.circular(18),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? GtColors.softBlush.withValues(alpha: 0.5)
                                    : GtColors.surfaceWhite,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: isSelected
                                      ? GtColors.burgundy
                                      : GtColors.cardBorder,
                                  width: isSelected ? 1.8 : 1.0,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                taskTitle ??
                                                    'General focus session',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: GtTheme.body(
                                                  size: 14,
                                                  weight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                            if (isSelected) ...[
                                              const SizedBox(width: 8),
                                              const GtStatusChip(
                                                label: 'Selected',
                                                foreground:
                                                    GtColors.surfaceWhite,
                                                background: GtColors.burgundy,
                                                icon:
                                                    Icons.radio_button_checked,
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Started ${DateFormat('EEE d MMM · HH:mm').format(s.startedAt.toLocal())}',
                                          style: GtTheme.body(
                                            size: 12,
                                            color: GtColors.mutedInk,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        dur,
                                        style: GtTheme.display(
                                          size: 16,
                                          tabular: true,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      GtStatusChip(
                                        label: s.state.label,
                                        foreground: GtColors.burgundy,
                                        background: GtColors.softBlush,
                                        icon:
                                            s.state == FocusSessionState.running
                                            ? Icons.play_arrow_rounded
                                            : Icons.pause_rounded,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                    ],
                    const SizedBox(height: 16),
                    Text(
                      'SESSION HISTORY',
                      style: GtTheme.body(
                        size: 12,
                        weight: FontWeight.w700,
                        color: GtColors.mutedInk,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (history.isEmpty)
                      const GtEmptyState(
                        artKind: GtEmptyArtKind.focus,
                        title: 'No focus sessions yet',
                        message: 'Start a focus session above to record your work time.',
                      )
                    else
                      ...history.map((s) {
                        final dur = _formatDuration(
                          s.currentActiveDuration(nowUtc),
                        );
                        final taskTitle = _taskTitle(s.taskId);
                        final isActiveItem =
                            s.state == FocusSessionState.running ||
                            s.state == FocusSessionState.paused;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: InkWell(
                            onTap: isActiveItem
                                ? () =>
                                      widget.workspace.selectFocusSession(s.id)
                                : null,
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
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          taskTitle ?? 'General focus session',
                                          style: GtTheme.body(
                                            size: 14,
                                            weight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          DateFormat('EEE d MMM · HH:mm')
                                              .format(s.startedAt.toLocal()),
                                          style: GtTheme.body(
                                            size: 12,
                                            color: GtColors.mutedInk,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        dur,
                                        style: GtTheme.display(
                                          size: 16,
                                          tabular: true,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      GtStatusChip(
                                        label: s.state.label,
                                        foreground:
                                            s.state ==
                                                FocusSessionState.finished
                                            ? GtColors.statusNavy
                                            : GtColors.burgundy,
                                        background:
                                            s.state ==
                                                FocusSessionState.finished
                                            ? GtColors.statusBlueBg
                                            : GtColors.softBlush,
                                        icon:
                                            s.state ==
                                                FocusSessionState.finished
                                            ? Icons.check_circle_outline_rounded
                                            : s.state ==
                                                  FocusSessionState.running
                                            ? Icons.play_arrow_rounded
                                            : Icons.pause_rounded,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
