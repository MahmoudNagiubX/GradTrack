import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/auth_models.dart';
import '../../data/models/submission_models.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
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
    final controller = TextEditingController();
    String? errorMsg;
    var busy = false;

    await showDialog<void>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Add team member'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Enter the teammate’s Student User ID (UUID). They can copy it from their Profile or Team sheet.',
                    style: GtTheme.body(size: 13, color: GtColors.mutedInk),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    decoration: InputDecoration(
                      labelText: 'Student User ID',
                      errorText: errorMsg,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: busy
                      ? null
                      : () async {
                          final raw = controller.text.trim();
                          if (raw.isEmpty) {
                            setDialogState(
                              () => errorMsg = 'Enter a student User ID.',
                            );
                            return;
                          }
                          setDialogState(() {
                            busy = true;
                            errorMsg = null;
                          });
                          try {
                            await widget.session.addMemberToSelectedTeam(raw);
                            if (context.mounted) Navigator.pop(context);
                          } on ApiException catch (e) {
                            setDialogState(() => errorMsg = e.message);
                          } finally {
                            setDialogState(() => busy = false);
                          }
                        },
                  child: Text(busy ? 'Adding…' : 'Add'),
                ),
              ],
            );
          },
        );
      },
    );
    controller.dispose();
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
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.62,
          minChildSize: 0.42,
          maxChildSize: 0.9,
          builder: (context, scrollController) {
            return ListenableBuilder(
              listenable: Listenable.merge([widget.session, widget.workspace]),
              builder: (context, _) {
                final team = widget.session.selectedTeam;
                if (team == null) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: GtEmptyState(
                      title: 'No active team',
                      message: 'Create or join a team to view teammates.',
                    ),
                  );
                }

                return ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 5,
                        decoration: BoxDecoration(
                          color: GtColors.dotInactive,
                          borderRadius: BorderRadius.circular(9),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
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
                    if (widget.session.teams.length > 1) ...[
                      const SizedBox(height: 10),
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
                                child: Text(t.name),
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
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: GtColors.warmSurface,
                        borderRadius: BorderRadius.circular(
                          GtTheme.radiusControl,
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Your User ID: ${user.id}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GtTheme.body(
                                size: 12,
                                color: GtColors.mutedInk,
                                tabular: true,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Copy User ID',
                            onPressed: () async {
                              await Clipboard.setData(
                                ClipboardData(text: user.id),
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('User ID copied')),
                              );
                            },
                            icon: const Icon(
                              Icons.copy_rounded,
                              size: 16,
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
                        size: 11,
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
        return DraggableScrollableSheet(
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
                        width: 44,
                        height: 5,
                        decoration: BoxDecoration(
                          color: GtColors.dotInactive,
                          borderRadius: BorderRadius.circular(9),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text('Submissions', style: GtTheme.display(size: 20)),
                    const SizedBox(height: 4),
                    Text(
                      'Select a milestone to inspect versions, feedback, or upload.',
                      style: GtTheme.body(size: 13, color: GtColors.mutedInk),
                    ),
                    const SizedBox(height: 14),
                    if (milestones.isEmpty)
                      const GtEmptyState(
                        title: 'No milestones yet',
                        message: 'Milestones will appear here once assigned to your team.',
                        icon: Icons.upload_file_outlined,
                      )
                    else
                      ...milestones.map((m) {
                        final latest = widget.workspace.latestVersionFor(m.id);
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
                                          m.name,
                                          style: GtTheme.body(
                                            size: 15,
                                            weight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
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
                                                background: GtColors.softBlush,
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
        );
      },
    );
  }

  Future<void> _editServerUrl() async {
    final controller = TextEditingController(text: widget.session.apiBaseUrl);
    String? errorText;
    await showDialog<void>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('API Server URL'),
              content: TextField(
                controller: controller,
                decoration: InputDecoration(
                  labelText: 'Base URL',
                  errorText: errorText,
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () async {
                    final err = AppConfig.validateBaseUrl(controller.text);
                    if (err != null) {
                      setDialogState(() => errorText = err);
                      return;
                    }
                    await widget.session.updateApiBaseUrl(controller.text);
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
    controller.dispose();
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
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
            'You will need your email and password to sign in again. Unsaved form edits on this device will be cleared.',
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
            label: 'Notifications',
            badge: unreadCount > 0 ? '$unreadCount' : null,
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

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            Text(
              'More',
              style: GtTheme.display(size: 24, weight: FontWeight.w700),
            ),
            const SizedBox(height: 14),
            Material(
              color: GtColors.warmSurface,
              borderRadius: BorderRadius.circular(GtTheme.radiusCard),
              child: InkWell(
                key: const Key('more_profile_summary_card'),
                onTap: _openProfile,
                borderRadius: BorderRadius.circular(GtTheme.radiusCard),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      if (widget.session.avatarBytes != null)
                        ClipOval(
                          child: Image.memory(
                            widget.session.avatarBytes!,
                            width: 56,
                            height: 56,
                            fit: BoxFit.cover,
                          ),
                        )
                      else
                        GtInitialsAvatar(
                          displayName: user.displayName,
                          size: 56,
                        ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GtTheme.body(
                                size: 15,
                                weight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GtTheme.body(
                                size: 12,
                                color: GtColors.mutedInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      GtStatusChip(
                        label: user.systemRole.toUpperCase(),
                        foreground: GtColors.ink,
                        background: GtColors.surfaceWhite,
                        icon: Icons.school_outlined,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (user.isStudent) ...[
              const SizedBox(height: 14),
              _QuickActionGrid(tiles: tiles),
            ],
            const SizedBox(height: 14),
            _MenuCard(
              children: [
                ListTile(
                  key: const Key('more_api_server_tile'),
                  leading: const Icon(
                    Icons.dns_outlined,
                    color: GtColors.mutedInk,
                  ),
                  title: const Text('API server'),
                  subtitle: Text(widget.session.apiBaseUrl),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _editServerUrl,
                ),
                const Divider(),
                ListTile(
                  key: const Key('more_sign_out_tile'),
                  leading: const Icon(
                    Icons.logout_rounded,
                    color: GtColors.supportingRed,
                  ),
                  title: Text(
                    'Sign out',
                    style: GtTheme.body(
                      size: 15,
                      weight: FontWeight.w600,
                      color: GtColors.supportingRed,
                    ),
                  ),
                  onTap: _confirmSignOut,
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
  });

  final Key key;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? badge;
}

class _QuickActionGrid extends StatelessWidget {
  const _QuickActionGrid({required this.tiles});

  final List<_QuickTileData> tiles;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < tiles.length; i += 3) {
      final slice = tiles.sublist(i, (i + 3).clamp(0, tiles.length));
      if (i > 0) rows.add(const SizedBox(height: 10));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: List.generate(3, (col) {
              if (col >= slice.length) {
                return const Expanded(child: SizedBox.shrink());
              }
              final tile = slice[col];
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: col < 2 ? 10 : 0),
                  child: Material(
                    color: GtColors.surfaceWhite,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(GtTheme.radiusMedium),
                      side: const BorderSide(color: GtColors.cardBorder),
                    ),
                    child: InkWell(
                      key: tile.key,
                      onTap: tile.onTap,
                      borderRadius: BorderRadius.circular(GtTheme.radiusMedium),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: GtColors.softBlush,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    tile.icon,
                                    size: 20,
                                    color: GtColors.burgundy,
                                  ),
                                ),
                                if (tile.badge != null)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: GtColors.softBlush,
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                    child: Text(
                                      tile.badge!,
                                      style: GtTheme.body(
                                        size: 11,
                                        weight: FontWeight.w700,
                                        color: GtColors.burgundy,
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
                                size: 13.5,
                                weight: FontWeight.w700,
                              ),
                            ),
                          ],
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
