import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/auth_models.dart';
import '../../data/models/submission_models.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../widgets/gt_animations.dart';
import '../widgets/gt_illustrations.dart';
import '../widgets/gt_logo.dart';
import '../widgets/gt_states.dart';
import 'focus_screen.dart';
import 'inventory_screen.dart';
import 'meetings_screen.dart';
import 'milestone_detail_screen.dart';
import 'notifications_screen.dart';
import 'profile_detail_screen.dart';

/// More tab (`ms_more.dc.html`): 3-column quick-action hub for implemented
/// student features (including Meetings and Purchases),
/// API server configuration, and confirmed Sign out.
class MoreProfileScreen extends StatefulWidget {
  const MoreProfileScreen({
    super.key,
    required this.session,
    required this.workspace,
    this.onOpenProjectTab,
  });

  final SessionController session;
  final WorkspaceController workspace;
  final VoidCallback? onOpenProjectTab;

  @override
  State<MoreProfileScreen> createState() => _MoreProfileScreenState();
}

class _MoreProfileScreenState extends State<MoreProfileScreen> {
  Future<void> _addMemberDialog() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _AddMemberDialog(session: widget.session),
    );
  }

  Future<void> _openTeamSheet(UserProfile user) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: GtColors.surfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(GtTheme.radiusModal),
        ),
      ),
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.64,
            minChildSize: 0.42,
            maxChildSize: 0.9,
            builder: (context, scrollController) {
              return ListenableBuilder(
                listenable: Listenable.merge([
                  widget.session,
                  widget.workspace,
                ]),
                builder: (context, _) {
                  final team = widget.session.selectedTeam;
                  if (team == null) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: GtEmptyState(
                        artKind: GtEmptyArtKind.team,
                        title: 'No active team',
                        message: 'Create or join a team to view teammates.',
                      ),
                    );
                  }

                  final hasSupervisor = team.supervisorId != null;

                  return ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: GtColors.dotInactive,
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: GtColors.softBlush,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: const Icon(
                              Icons.groups_outlined,
                              size: 20,
                              color: GtColors.burgundy,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Team · ${team.name}',
                              style: GtTheme.display(size: 20),
                            ),
                          ),
                          if (widget.session.isCurrentUserTeamLeader)
                            TextButton.icon(
                              key: const Key('team_sheet_add_member_button'),
                              onPressed: _addMemberDialog,
                              icon: const Icon(
                                Icons.person_add_alt_1_rounded,
                                size: 16,
                              ),
                              label: const Text('Add'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: GtStatusChip(
                          label: hasSupervisor
                              ? 'Supervisor assigned'
                              : 'No supervisor yet',
                          foreground: hasSupervisor
                              ? GtColors.statusNavy
                              : GtColors.mutedInk,
                          background: hasSupervisor
                              ? GtColors.statusBlueBg
                              : GtColors.warmSurface,
                          icon: hasSupervisor
                              ? Icons.verified_user_outlined
                              : Icons.schedule_rounded,
                        ),
                      ),
                      if (widget.session.teams.length > 1) ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: team.id,
                          decoration: const InputDecoration(
                            labelText: 'Active team',
                          ),
                          items: widget.session.teams
                              .map(
                                (t) => DropdownMenuItem(
                                  value: t.id,
                                  child: Text(
                                    t.name,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (id) {
                            if (id != null) {
                              widget.session.selectTeam(id);
                              widget.workspace.ensureLoaded(force: true);
                            }
                          },
                        ),
                      ],
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                        decoration: BoxDecoration(
                          color: GtColors.warmSurface,
                          borderRadius: BorderRadius.circular(
                            GtTheme.radiusControl,
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'YOUR USER ID',
                                    style: GtTheme.body(
                                      size: 11.5,
                                      weight: FontWeight.w700,
                                      color: GtColors.mutedInk,
                                      letterSpacing: 1.0,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    user.id,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GtTheme.body(
                                      size: 12.5,
                                      weight: FontWeight.w600,
                                      color: GtColors.ink,
                                      tabular: true,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Copy User ID',
                              onPressed: () async {
                                await Clipboard.setData(
                                  ClipboardData(text: user.id),
                                );
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context)
                                  ..hideCurrentSnackBar()
                                  ..showSnackBar(
                                    const SnackBar(
                                      content: Text('User ID copied'),
                                    ),
                                  );
                              },
                              icon: const Icon(
                                Icons.copy_rounded,
                                size: 17,
                                color: GtColors.burgundy,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'MEMBERS (${team.members.length})',
                        style: GtTheme.body(
                          size: 12,
                          weight: FontWeight.w700,
                          color: GtColors.mutedInk,
                          letterSpacing: 1.1,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ...List.generate(team.members.length, (i) {
                        final m = team.members[i];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            children: [
                              GtInitialsAvatar(
                                displayName: m.displayName,
                                size: 36,
                                background: GtColors.avatarColorForIndex(i),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  m.displayName,
                                  style: GtTheme.body(
                                    size: 14,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              GtStatusChip(
                                label: m.isLeader ? 'Team Lead' : 'Member',
                                foreground: m.isLeader
                                    ? GtColors.burgundy
                                    : GtColors.mutedInk,
                                background: m.isLeader
                                    ? GtColors.softBlush
                                    : GtColors.softDivider,
                                icon: m.isLeader
                                    ? Icons.verified_user_outlined
                                    : Icons.person_outline_rounded,
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  );
                },
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _openSubmissionsSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: GtColors.surfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(GtTheme.radiusModal),
        ),
      ),
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.62,
            minChildSize: 0.4,
            maxChildSize: 0.9,
            builder: (context, scrollController) {
              return ListenableBuilder(
                listenable: widget.workspace,
                builder: (context, _) {
                  final milestones = widget.workspace.milestones;
                  return ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: GtColors.dotInactive,
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: GtColors.softBlush,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: const Icon(
                              Icons.upload_file_outlined,
                              size: 20,
                              color: GtColors.burgundy,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Submissions',
                                  style: GtTheme.display(size: 20),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Select a milestone to inspect versions, feedback, or upload.',
                                  style: GtTheme.body(
                                    size: 13,
                                    color: GtColors.mutedInk,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (milestones.isEmpty)
                        const GtEmptyState(
                          artKind: GtEmptyArtKind.milestones,
                          title: 'No milestones yet',
                          message:
                              'Milestones from your supervisor appear here.',
                        )
                      else
                        ...milestones.map((m) {
                          final latest = widget.workspace.latestVersionFor(
                            m.id,
                          );
                          final status = widget.workspace.reviewStatusFor(m.id);
                          final (fg, bg, icon) = switch (status) {
                            ReviewStatus.notSubmitted => (
                              GtColors.mutedInk,
                              GtColors.warmSurface,
                              Icons.radio_button_unchecked_rounded,
                            ),
                            ReviewStatus.pendingReview => (
                              GtColors.statusCobalt,
                              GtColors.statusBlueBg,
                              Icons.hourglass_top_rounded,
                            ),
                            ReviewStatus.returned => (
                              GtColors.supportingRed,
                              GtColors.errorBg,
                              Icons.feedback_outlined,
                            ),
                            ReviewStatus.approved => (
                              GtColors.statusNavy,
                              GtColors.statusBlueBg,
                              Icons.verified_outlined,
                            ),
                          };

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: InkWell(
                              onTap: () {
                                Navigator.pop(sheetContext);
                                Navigator.of(this.context).push(
                                  GtTheme.pageRoute<void>(
                                    builder: (_) => MilestoneDetailScreen(
                                      session: widget.session,
                                      workspace: widget.workspace,
                                      milestoneId: m.id,
                                    ),
                                  ),
                                );
                              },
                              borderRadius: BorderRadius.circular(18),
                              child: Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: GtColors.surfaceWhite,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: GtColors.cardBorder,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            m.name,
                                            style: GtTheme.body(
                                              size: 15,
                                              weight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Due ${DateFormat('EEE d MMM').format(m.dueAt.toLocal())}',
                                            style: GtTheme.body(
                                              size: 12,
                                              color: GtColors.mutedInk,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 6,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              GtStatusChip(
                                                label: status.label,
                                                foreground: fg,
                                                background: bg,
                                                icon: icon,
                                              ),
                                              if (latest != null)
                                                GtStatusChip(
                                                  label:
                                                      'v${latest.versionNumber}',
                                                  foreground: GtColors.burgundy,
                                                  background:
                                                      GtColors.softBlush,
                                                  icon: Icons.layers_outlined,
                                                ),
                                              if (latest?.isLate == true)
                                                const GtLateBadge(),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(
                                      Icons.chevron_right_rounded,
                                      color: GtColors.mutedInk,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                    ],
                  );
                },
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _editServerUrl() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: GtColors.surfaceWhite,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(GtTheme.radiusModal),
        ),
      ),
      builder: (_) => _ServerUrlSheet(session: widget.session),
    );
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: GtColors.surfaceWhite,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(GtTheme.radiusFeatureCard),
          ),
          icon: Center(
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: GtColors.errorBg,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(
                Icons.logout_rounded,
                color: GtColors.supportingRed,
                size: 24,
              ),
            ),
          ),
          title: Text(
            'Sign out of GradTrack?',
            textAlign: TextAlign.center,
            style: GtTheme.display(size: 20, weight: FontWeight.w700),
          ),
          content: Text(
            'Sign back in anytime with your email and password.',
            textAlign: TextAlign.center,
            style: GtTheme.body(size: 14, color: GtColors.mutedInk),
          ),
          actionsAlignment: MainAxisAlignment.center,
          actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          actions: [
            TextButton(
              key: const Key('sign_out_cancel_button'),
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('sign_out_confirm_button'),
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                backgroundColor: GtColors.supportingRed,
                foregroundColor: GtColors.surfaceWhite,
                minimumSize: const Size(120, 44),
              ),
              child: const Text('Sign out'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      widget.workspace.clear();
      await widget.session.signOut();
    }
  }

  void _openProfile() {
    Navigator.of(context).push(
      GtTheme.pageRoute<void>(
        builder: (_) => ProfileDetailScreen(session: widget.session),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.session, widget.workspace]),
      builder: (context, _) {
        final user = widget.session.currentUser;
        final team = widget.session.selectedTeam;
        if (user == null) return const SizedBox.shrink();

        final roleLabel = widget.session.isCurrentUserTeamLeader
            ? 'Team Lead'
            : 'Student';
        final subtitle = team != null
            ? '$roleLabel · ${team.name}'
            : user.email;
        final unreadCount = widget.workspace.unreadReminderCount;
        final activeFocusCount = widget.workspace.activeFocusSessions.length;
        final avatarBytes = widget.session.avatarBytes;

        final tiles = <_QuickTileData>[
          _QuickTileData(
            key: const Key('more_tile_team'),
            icon: Icons.groups_outlined,
            label: 'Team',
            badge: team != null ? '${team.members.length}' : null,
            onTap: () => _openTeamSheet(user),
          ),
          _QuickTileData(
            key: const Key('more_tile_milestones'),
            icon: Icons.flag_outlined,
            label: 'Milestones',
            badge: widget.workspace.milestones.isNotEmpty
                ? '${widget.workspace.milestones.length}'
                : null,
            onTap: () => widget.onOpenProjectTab?.call(),
          ),
          _QuickTileData(
            key: const Key('more_tile_submissions'),
            icon: Icons.upload_file_outlined,
            label: 'Submissions',
            onTap: _openSubmissionsSheet,
          ),
          _QuickTileData(
            key: const Key('more_tile_focus'),
            icon: Icons.timer_outlined,
            label: 'Focus',
            badge: activeFocusCount > 0 ? '$activeFocusCount' : null,
            iconColor: GtColors.statusNavy,
            iconBg: GtColors.statusBlueBg,
            onTap: () {
              Navigator.of(context).push(
                GtTheme.pageRoute<void>(
                  builder: (_) => FocusScreen(
                    session: widget.session,
                    workspace: widget.workspace,
                  ),
                ),
              );
            },
          ),
          _QuickTileData(
            key: const Key('more_tile_meetings'),
            icon: Icons.event_note_outlined,
            label: 'Meetings',
            iconColor: GtColors.statusNavy,
            iconBg: GtColors.statusBlueBg,
            onTap: () {
              Navigator.of(context).push(
                GtTheme.pageRoute<void>(
                  builder: (_) => MeetingsScreen(
                    session: widget.session,
                    workspace: widget.workspace,
                  ),
                ),
              );
            },
          ),
          _QuickTileData(
            key: const Key('more_tile_purchases'),
            icon: Icons.inventory_2_outlined,
            label: 'Purchases',
            iconColor: GtColors.statusNavy,
            iconBg: GtColors.statusBlueBg,
            onTap: () {
              Navigator.of(context).push(
                GtTheme.pageRoute<void>(
                  builder: (_) => InventoryScreen(session: widget.session),
                ),
              );
            },
          ),
          _QuickTileData(
            key: const Key('more_tile_notifications'),
            icon: Icons.notifications_none_rounded,
            label: 'Alerts',
            badge: unreadCount > 0 ? '$unreadCount' : null,
            highlightBadge: unreadCount > 0,
            onTap: () {
              Navigator.of(context).push(
                GtTheme.pageRoute<void>(
                  builder: (_) => NotificationsScreen(
                    session: widget.session,
                    workspace: widget.workspace,
                  ),
                ),
              );
            },
          ),
          _QuickTileData(
            key: const Key('more_tile_profile'),
            icon: Icons.person_outline_rounded,
            label: 'Profile',
            onTap: _openProfile,
          ),
        ];

        return Stack(
          children: [
            const Positioned.fill(
              child: GtCanvasBackdrop(variant: GtCanvasVariant.more),
            ),
            ListView(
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
                        variant: GtBackdropVariant.more,
                        height: 82,
                      ),
                    ),
                    GtRiseIn(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'More',
                            style: GtTheme.display(
                              size: 24,
                              weight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            team != null ? team.name : 'Workspace & settings',
                            style: GtTheme.body(
                              size: 13.5,
                              color: GtColors.mutedInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                GtRiseIn(
                  delay: const Duration(milliseconds: 40),
                  child: Semantics(
                    button: true,
                    label: 'Open profile for ${user.displayName}',
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(GtTheme.radiusCard),
                        boxShadow: [
                          BoxShadow(
                            color: GtColors.ink.withValues(alpha: 0.05),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Material(
                        color: GtColors.surfaceWhite,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            GtTheme.radiusCard,
                          ),
                          side: const BorderSide(color: GtColors.cardBorder),
                        ),
                        child: InkWell(
                          key: const Key('more_profile_summary_card'),
                          onTap: _openProfile,
                          borderRadius: BorderRadius.circular(
                            GtTheme.radiusCard,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              children: [
                                if (avatarBytes != null &&
                                    avatarBytes.isNotEmpty)
                                  ClipOval(
                                    child: Image.memory(
                                      avatarBytes,
                                      width: 52,
                                      height: 52,
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, _, _) =>
                                          GtInitialsAvatar(
                                            displayName: user.displayName,
                                            size: 52,
                                          ),
                                    ),
                                  )
                                else
                                  GtInitialsAvatar(
                                    displayName: user.displayName,
                                    size: 52,
                                  ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              user.displayName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: GtTheme.body(
                                                size: 15.5,
                                                weight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          GtStatusChip(
                                            label: user.systemRole
                                                .toUpperCase(),
                                            foreground: GtColors.burgundy,
                                            background: GtColors.softBlush,
                                            icon: Icons.school_outlined,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: GtTheme.body(
                                          size: 13,
                                          color: GtColors.mutedInk,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Icon(
                                  Icons.chevron_right_rounded,
                                  color: GtColors.mutedInk,
                                  size: 20,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (user.isStudent) ...[
                  const SizedBox(height: 18),
                  Text(
                    'WORKSPACE TOOLS',
                    style: GtTheme.body(
                      size: 12,
                      weight: FontWeight.w700,
                      color: GtColors.mutedInk,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 10),
                  GtRiseIn(
                    delay: const Duration(milliseconds: 80),
                    child: _QuickActionGrid(tiles: tiles),
                  ),
                ],
                const SizedBox(height: 18),
                Text(
                  'APP & ACCOUNT',
                  style: GtTheme.body(
                    size: 12,
                    weight: FontWeight.w700,
                    color: GtColors.mutedInk,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 10),
                GtRiseIn(
                  delay: const Duration(milliseconds: 120),
                  child: _MenuCard(
                    children: [
                      ListTile(
                        key: const Key('more_api_server_tile'),
                        leading: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: GtColors.statusBlueBg,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.dns_outlined,
                            size: 18,
                            color: GtColors.statusNavy,
                          ),
                        ),
                        title: Text(
                          'API server',
                          style: GtTheme.body(
                            size: 14.5,
                            weight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          widget.session.apiBaseUrl,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GtTheme.body(
                            size: 12.5,
                            color: GtColors.mutedInk,
                          ),
                        ),
                        trailing: const Icon(
                          Icons.chevron_right_rounded,
                          color: GtColors.mutedInk,
                        ),
                        onTap: _editServerUrl,
                      ),
                      const Divider(),
                      ListTile(
                        key: const Key('more_sign_out_tile'),
                        leading: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: GtColors.errorBg,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.logout_rounded,
                            size: 18,
                            color: GtColors.supportingRed,
                          ),
                        ),
                        title: Text(
                          'Sign out',
                          style: GtTheme.body(
                            size: 14.5,
                            weight: FontWeight.w600,
                            color: GtColors.supportingRed,
                          ),
                        ),
                        onTap: _confirmSignOut,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _QuickTileData {
  const _QuickTileData({
    required this.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.badge,
    this.iconColor = GtColors.burgundy,
    this.iconBg = GtColors.softBlush,
    this.highlightBadge = false,
  });

  final Key key;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? badge;
  final Color iconColor;
  final Color iconBg;
  final bool highlightBadge;
}

class _QuickActionGrid extends StatelessWidget {
  const _QuickActionGrid({required this.tiles});

  final List<_QuickTileData> tiles;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(1.0);
        final columns = (constraints.maxWidth < 316 || textScale > 1.35)
            ? 2
            : 3;
        final rows = <Widget>[];
        for (var i = 0; i < tiles.length; i += columns) {
          final slice = tiles.sublist(i, (i + columns).clamp(0, tiles.length));
          if (i > 0) rows.add(const SizedBox(height: 10));
          rows.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: List.generate(columns, (col) {
                  if (col >= slice.length) {
                    return const Expanded(child: SizedBox.shrink());
                  }
                  final tile = slice[col];
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: col < columns - 1 ? 10 : 0,
                      ),
                      child: Semantics(
                        button: true,
                        label: tile.badge != null
                            ? '${tile.label}, ${tile.badge}'
                            : tile.label,
                        child: Material(
                          color: GtColors.surfaceWhite,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              GtTheme.radiusMedium,
                            ),
                            side: const BorderSide(color: GtColors.cardBorder),
                          ),
                          child: InkWell(
                            key: tile.key,
                            onTap: tile.onTap,
                            borderRadius: BorderRadius.circular(
                              GtTheme.radiusMedium,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 13,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Container(
                                        width: 38,
                                        height: 38,
                                        decoration: BoxDecoration(
                                          color: tile.iconBg,
                                          borderRadius: BorderRadius.circular(
                                            11,
                                          ),
                                        ),
                                        child: Icon(
                                          tile.icon,
                                          size: 20,
                                          color: tile.iconColor,
                                        ),
                                      ),
                                      if (tile.badge != null)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: tile.highlightBadge
                                                ? GtColors.accentCrimson
                                                : GtColors.softBlush,
                                            borderRadius: BorderRadius.circular(
                                              99,
                                            ),
                                          ),
                                          child: Text(
                                            tile.badge!,
                                            style: GtTheme.body(
                                              size: 11.5,
                                              weight: FontWeight.w700,
                                              color: tile.highlightBadge
                                                  ? GtColors.surfaceWhite
                                                  : GtColors.burgundy,
                                              tabular: true,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    tile.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GtTheme.body(
                                      size: 13,
                                      weight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          );
        }
        return Column(children: rows);
      },
    );
  }
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: GtColors.surfaceWhite,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(GtTheme.radiusCard),
        side: const BorderSide(color: GtColors.cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _AddMemberDialog extends StatefulWidget {
  const _AddMemberDialog({required this.session});

  final SessionController session;

  @override
  State<_AddMemberDialog> createState() => _AddMemberDialogState();
}

class _AddMemberDialogState extends State<_AddMemberDialog> {
  final _controller = TextEditingController();
  String? _errorMsg;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final raw = _controller.text.trim();
    if (raw.isEmpty) {
      setState(() => _errorMsg = 'Enter a student User ID.');
      return;
    }
    setState(() {
      _busy = true;
      _errorMsg = null;
    });
    try {
      await widget.session.addMemberToSelectedTeam(raw);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.pop(context);
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Team member added.')));
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _errorMsg = e.message);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: GtColors.surfaceWhite,
      title: const Text('Add team member'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Paste your teammate’s Student User ID from their Profile or Team sheet.',
            style: GtTheme.body(size: 13, color: GtColors.mutedInk),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            enabled: !_busy,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Student User ID',
              errorText: _errorMsg,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GtRingSpinner(size: 16, color: GtColors.surfaceWhite),
                    SizedBox(width: 8),
                    Text('Adding…'),
                  ],
                )
              : const Text('Add'),
        ),
      ],
    );
  }
}

class _ServerUrlSheet extends StatefulWidget {
  const _ServerUrlSheet({required this.session});

  final SessionController session;

  @override
  State<_ServerUrlSheet> createState() => _ServerUrlSheetState();
}

class _ServerUrlSheetState extends State<_ServerUrlSheet> {
  late final TextEditingController _controller;
  String? _errorText;
  bool _checking = false;
  String? _healthMessage;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.session.apiBaseUrl);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _testHealth() async {
    if (_checking) return;
    final validation = AppConfig.validateBaseUrl(_controller.text);
    if (validation != null) {
      setState(() => _errorText = validation);
      return;
    }
    setState(() {
      _errorText = null;
      _checking = true;
      _healthMessage = null;
    });
    await widget.session.updateApiBaseUrl(_controller.text);
    try {
      final ok = await widget.session.checkServerHealth();
      if (!mounted) return;
      setState(() {
        _healthMessage = ok
            ? 'Connected: GET /health returned ok'
            : 'Unexpected response from /health';
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _healthMessage = e.message);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _save() async {
    if (_checking) return;
    final err = AppConfig.validateBaseUrl(_controller.text);
    if (err != null) {
      setState(() => _errorText = err);
      return;
    }
    await widget.session.updateApiBaseUrl(_controller.text);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final maxHeight = math.min(
      media.size.height * 0.85,
      math.max(
        240.0,
        media.size.height -
            media.viewInsets.bottom -
            media.viewPadding.top -
            16,
      ),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: GtColors.dotInactive,
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: GtColors.statusBlueBg,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(
                        Icons.dns_outlined,
                        size: 20,
                        color: GtColors.statusNavy,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'API Server URL',
                        style: GtTheme.display(size: 20),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: _checking
                          ? null
                          : () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Set the FastAPI backend URL (e.g. http://127.0.0.1:8000 with adb reverse).',
                  style: GtTheme.body(size: 13, color: GtColors.mutedInk),
                ),
                const SizedBox(height: 14),
                TextField(
                  key: const Key('server_url_field'),
                  controller: _controller,
                  enabled: !_checking,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _save(),
                  decoration: InputDecoration(
                    labelText: 'Base URL',
                    hintText: 'http://127.0.0.1:8000',
                    errorText: _errorText,
                  ),
                ),
                if (_healthMessage != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _healthMessage!,
                    style: GtTheme.body(
                      size: 13,
                      weight: FontWeight.w600,
                      color: _healthMessage!.startsWith('Connected')
                          ? GtColors.statusNavy
                          : GtColors.supportingRed,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        key: const Key('server_url_test_button'),
                        onPressed: _checking ? null : _testHealth,
                        child: _checking
                            ? const GtRingSpinner(
                                size: 18,
                                color: GtColors.burgundy,
                              )
                            : const Text('Test /health'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        key: const Key('server_url_save_button'),
                        onPressed: _checking ? null : _save,
                        child: const Text('Save'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
