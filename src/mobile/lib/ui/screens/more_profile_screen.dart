import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_error.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/auth_models.dart';
import '../../state/session_controller.dart';
import '../../state/workspace_controller.dart';
import '../widgets/gt_states.dart';
import 'focus_screen.dart';
import 'notifications_screen.dart';

/// More tab: Profile editing (`PATCH /auth/me`, avatar upload/delete),
/// Team roster + leader member management, Focus & Notifications shortcuts,
/// API server configuration, and Sign out.
class MoreProfileScreen extends StatefulWidget {
  const MoreProfileScreen({
    super.key,
    required this.session,
    required this.workspace,
  });

  final SessionController session;
  final WorkspaceController workspace;

  @override
  State<MoreProfileScreen> createState() => _MoreProfileScreenState();
}

class _MoreProfileScreenState extends State<MoreProfileScreen> {
  Future<void> _editProfile(UserProfile user) async {
    final nameCtrl = TextEditingController(text: user.displayName);
    final numberCtrl = TextEditingController(text: user.studentNumber ?? '');
    final facultyCtrl = TextEditingController(text: user.faculty ?? '');
    final deptCtrl = TextEditingController(text: user.department ?? '');
    final levelCtrl = TextEditingController(text: user.academicLevel ?? '');
    final bioCtrl = TextEditingController(text: user.bio ?? '');
    String? errorMsg;
    bool saving = false;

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
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                24 + MediaQuery.of(context).viewInsets.bottom,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Edit profile', style: GtTheme.display(size: 20)),
                    const SizedBox(height: 12),
                    if (errorMsg != null) ...[
                      GtErrorBanner(message: errorMsg!),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Display name',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: numberCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Student ID',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: facultyCtrl,
                      decoration: const InputDecoration(labelText: 'Faculty'),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: deptCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Department',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: levelCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Academic level',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: bioCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(labelText: 'Bio'),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: saving
                          ? null
                          : () async {
                              if (nameCtrl.text.trim().isEmpty) {
                                setSheetState(
                                  () => errorMsg =
                                      'Display name cannot be empty.',
                                );
                                return;
                              }
                              setSheetState(() {
                                saving = true;
                                errorMsg = null;
                              });
                              try {
                                await widget.session.updateProfile(
                                  UserProfileUpdate(
                                    displayName: nameCtrl.text,
                                    studentNumber: numberCtrl.text,
                                    faculty: facultyCtrl.text,
                                    department: deptCtrl.text,
                                    academicLevel: levelCtrl.text,
                                    bio: bioCtrl.text,
                                  ),
                                );
                                if (context.mounted) Navigator.pop(context);
                              } on ApiException catch (e) {
                                setSheetState(() => errorMsg = e.message);
                              } finally {
                                setSheetState(() => saving = false);
                              }
                            },
                      child: Text(saving ? 'Saving…' : 'Save changes'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    nameCtrl.dispose();
    numberCtrl.dispose();
    facultyCtrl.dispose();
    deptCtrl.dispose();
    levelCtrl.dispose();
    bioCtrl.dispose();
  }

  Future<void> _uploadAvatar() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) return;
    if (bytes.length > 2 * 1024 * 1024) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Avatar must be 2 MiB or smaller.')),
      );
      return;
    }
    try {
      await widget.session.uploadAvatar(filename: file.name, bytes: bytes);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _addMemberDialog() async {
    final controller = TextEditingController();
    String? errorMsg;
    bool busy = false;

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
                    'Enter the teammate’s Student User ID (UUID). They can copy it from their More tab.',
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.session, widget.workspace]),
      builder: (context, _) {
        final user = widget.session.currentUser;
        final team = widget.session.selectedTeam;
        if (user == null) return const SizedBox.shrink();

        return ListView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
          children: [
            Text('More & Profile', style: GtTheme.display(size: 24)),
            const SizedBox(height: 14),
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
                  Row(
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
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user.displayName,
                              style: GtTheme.display(size: 19),
                            ),
                            Text(
                              user.email,
                              style: GtTheme.body(
                                size: 13,
                                color: GtColors.mutedInk,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              children: [
                                GtStatusChip(
                                  label: user.systemRole.toUpperCase(),
                                  foreground: GtColors.burgundy,
                                  background: GtColors.softBlush,
                                ),
                                if (widget.session.isCurrentUserTeamLeader)
                                  const GtStatusChip(
                                    label: 'Team Lead',
                                    foreground: GtColors.statusNavy,
                                    background: GtColors.statusBlueBg,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _editProfile(user),
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('Edit profile'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _uploadAvatar,
                        icon: const Icon(Icons.photo_camera_outlined, size: 16),
                        label: const Text('Photo'),
                      ),
                      if (user.hasAvatar)
                        TextButton(
                          onPressed: widget.session.deleteAvatar,
                          child: const Text('Remove photo'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Divider(),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'User ID: ${user.id}',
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
                          await Clipboard.setData(ClipboardData(text: user.id));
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
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (user.isStudent)
              _MenuCard(
                children: [
                  ListTile(
                    leading: const Icon(
                      Icons.timer_outlined,
                      color: GtColors.burgundy,
                    ),
                    title: const Text('Focus sessions'),
                    subtitle: Text(
                      widget.workspace.activeFocusSessions.length > 1
                          ? '${widget.workspace.activeFocusSessions.length} active sessions'
                          : widget.workspace.activeFocusSession != null
                          ? 'Active session in progress'
                          : '${widget.workspace.focusSessions.length} recorded',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => FocusScreen(
                            session: widget.session,
                            workspace: widget.workspace,
                          ),
                        ),
                      );
                    },
                  ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(
                      Icons.notifications_none_rounded,
                      color: GtColors.burgundy,
                    ),
                    title: const Text('Deadline reminders'),
                    subtitle: Text(
                      '${widget.workspace.unreadReminderCount} unread',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => NotificationsScreen(
                            session: widget.session,
                            workspace: widget.workspace,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            if (team != null) ...[
              const SizedBox(height: 14),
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
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Team · ${team.name}',
                          style: GtTheme.display(size: 17),
                        ),
                        if (widget.session.isCurrentUserTeamLeader)
                          TextButton.icon(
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
                      const SizedBox(height: 8),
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
                    const SizedBox(height: 10),
                    ...List.generate(team.members.length, (i) {
                      final m = team.members[i];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            GtInitialsAvatar(
                              displayName: m.displayName,
                              size: 34,
                              background: GtColors.avatarColorForIndex(i),
                            ),
                            const SizedBox(width: 10),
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
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            _MenuCard(
              children: [
                ListTile(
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
                  onTap: () async {
                    widget.workspace.clear();
                    await widget.session.signOut();
                  },
                ),
              ],
            ),
          ],
        );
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
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: GtColors.cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}
