import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/network/api_error.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/auth_models.dart';
import '../../state/session_controller.dart';
import '../widgets/gt_illustrations.dart';
import '../widgets/gt_logo.dart';
import '../widgets/gt_states.dart';

/// Opens the profile editor modal sheet (`PATCH /auth/me`).
Future<void> showEditProfileSheet(
  BuildContext context, {
  required SessionController session,
  required UserProfile user,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: GtColors.surfaceWhite,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(GtTheme.radiusModal),
      ),
    ),
    builder: (_) => _EditProfileSheet(session: session, user: user),
  );
}

class _EditProfileSheet extends StatefulWidget {
  const _EditProfileSheet({required this.session, required this.user});

  final SessionController session;
  final UserProfile user;

  @override
  State<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends State<_EditProfileSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _numberCtrl;
  late final TextEditingController _facultyCtrl;
  late final TextEditingController _deptCtrl;
  late final TextEditingController _levelCtrl;
  late final TextEditingController _bioCtrl;
  String? _errorMsg;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.user.displayName);
    _numberCtrl = TextEditingController(text: widget.user.studentNumber ?? '');
    _facultyCtrl = TextEditingController(text: widget.user.faculty ?? '');
    _deptCtrl = TextEditingController(text: widget.user.department ?? '');
    _levelCtrl = TextEditingController(text: widget.user.academicLevel ?? '');
    _bioCtrl = TextEditingController(text: widget.user.bio ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _numberCtrl.dispose();
    _facultyCtrl.dispose();
    _deptCtrl.dispose();
    _levelCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) {
      setState(() => _errorMsg = 'Display name cannot be empty.');
      return;
    }
    setState(() {
      _saving = true;
      _errorMsg = null;
    });
    try {
      await widget.session.updateProfile(
        UserProfileUpdate(
          displayName: _nameCtrl.text,
          studentNumber: _numberCtrl.text,
          faculty: _facultyCtrl.text,
          department: _deptCtrl.text,
          academicLevel: _levelCtrl.text,
          bio: _bioCtrl.text,
        ),
      );
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorMsg = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
            if (_errorMsg != null) ...[
              GtErrorBanner(message: _errorMsg!),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _nameCtrl,
              decoration: const InputDecoration(labelText: 'Display name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _numberCtrl,
              decoration: const InputDecoration(labelText: 'Student ID'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _facultyCtrl,
              decoration: const InputDecoration(labelText: 'Faculty'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _deptCtrl,
              decoration: const InputDecoration(labelText: 'Department'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _levelCtrl,
              decoration: const InputDecoration(labelText: 'Academic level'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _bioCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Bio'),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Saving…' : 'Save changes'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dedicated Profile detail view matching `ms_profile.dc.html` using only
/// existing backend `UserProfile` and `Team` fields.
class ProfileDetailScreen extends StatefulWidget {
  const ProfileDetailScreen({super.key, required this.session});

  final SessionController session;

  static String maskStudentNumber(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return 'Not set';
    if (trimmed.length <= 4) return '••••';
    return '••••${trimmed.substring(trimmed.length - 4)}';
  }

  @override
  State<ProfileDetailScreen> createState() => _ProfileDetailScreenState();
}

enum _AvatarBusyState { idle, updating, removing }

class _ProfileDetailScreenState extends State<ProfileDetailScreen> {
  static const int _maxAvatarBytes = 2 * 1024 * 1024;

  bool _revealStudentNumber = false;
  _AvatarBusyState _avatarBusy = _AvatarBusyState.idle;

  bool get _isAvatarBusy => _avatarBusy != _AvatarBusyState.idle;

  void _showAvatarFeedback(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _uploadAvatar() async {
    if (_isAvatarBusy) return;
    setState(() => _avatarBusy = _AvatarBusyState.updating);

    try {
      final FilePickerResult? result;
      try {
        result = await FilePicker.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['png', 'jpg', 'jpeg'],
          withData: true,
        );
      } catch (_) {
        _showAvatarFeedback(
          'Could not open the photo picker. Please try again.',
        );
        return;
      }

      if (result == null || result.files.isEmpty) {
        return;
      }

      final file = result.files.first;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        _showAvatarFeedback(
          'Selected photo could not be read. Please choose another image.',
        );
        return;
      }

      if (bytes.length > _maxAvatarBytes) {
        _showAvatarFeedback('Avatar must be 2 MiB or smaller.');
        return;
      }

      try {
        await widget.session.uploadAvatar(filename: file.name, bytes: bytes);
      } on ApiException catch (e) {
        final msg = e.message.trim();
        _showAvatarFeedback(
          msg.isNotEmpty
              ? msg
              : 'Could not update profile photo. Please try again.',
        );
      } catch (_) {
        _showAvatarFeedback(
          'Could not update profile photo. Please try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _avatarBusy = _AvatarBusyState.idle);
      }
    }
  }

  Future<void> _removeAvatar() async {
    if (_isAvatarBusy) return;
    setState(() => _avatarBusy = _AvatarBusyState.removing);

    try {
      await widget.session.deleteAvatar();
    } on ApiException catch (e) {
      final msg = e.message.trim();
      _showAvatarFeedback(
        msg.isNotEmpty
            ? msg
            : 'Could not remove profile photo. Please try again.',
      );
    } catch (_) {
      _showAvatarFeedback('Could not remove profile photo. Please try again.');
    } finally {
      if (mounted) {
        setState(() => _avatarBusy = _AvatarBusyState.idle);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) {
        final user = widget.session.currentUser;
        final team = widget.session.selectedTeam;
        if (user == null) {
          return const Scaffold(backgroundColor: GtColors.offWhite);
        }

        final rawStudentNumber = user.studentNumber?.trim();
        final hasStudentNumber =
            rawStudentNumber != null && rawStudentNumber.isNotEmpty;
        final displayStudentNumber = hasStudentNumber
            ? (_revealStudentNumber
                  ? rawStudentNumber
                  : ProfileDetailScreen.maskStudentNumber(rawStudentNumber))
            : 'Not set';

        return Scaffold(
          backgroundColor: GtColors.offWhite,
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: Row(
                    children: [
                      _SquareIconButton(
                        icon: Icons.chevron_left_rounded,
                        tooltip: 'Back',
                        onTap: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Profile',
                          style: GtTheme.display(
                            size: 20,
                            weight: FontWeight.w700,
                          ),
                        ),
                      ),
                      _SquareIconButton(
                        key: const Key('profile_edit_button'),
                        icon: Icons.edit_outlined,
                        tooltip: 'Edit profile',
                        onTap: () => showEditProfileSheet(
                          context,
                          session: widget.session,
                          user: user,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                    children: [
                      GtFeatureCard(
                        padding: const EdgeInsets.all(22),
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: GtColors.surfaceWhite,
                                  width: 3,
                                ),
                              ),
                              child: widget.session.avatarBytes != null
                                  ? ClipOval(
                                      child: Image.memory(
                                        widget.session.avatarBytes!,
                                        width: 82,
                                        height: 82,
                                        fit: BoxFit.cover,
                                      ),
                                    )
                                  : GtInitialsAvatar(
                                      displayName: user.displayName,
                                      size: 82,
                                      background: GtColors.deepBurgundy,
                                    ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              user.displayName,
                              textAlign: TextAlign.center,
                              style: GtTheme.display(
                                size: 22,
                                color: GtColors.surfaceWhite,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                GtStatusChip(
                                  label: user.systemRole.toUpperCase(),
                                  foreground: GtColors.surfaceWhite,
                                  background: GtColors.surfaceWhite.withValues(
                                    alpha: 0.18,
                                  ),
                                  icon: Icons.school_outlined,
                                ),
                                if (widget.session.isCurrentUserTeamLeader &&
                                    team != null)
                                  GtStatusChip(
                                    label: 'Team Lead · ${team.name}',
                                    foreground: GtColors.burgundy,
                                    background: GtColors.surfaceWhite,
                                    icon: Icons.verified_user_outlined,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  key: const Key(
                                    'profile_upload_avatar_button',
                                  ),
                                  onPressed: _isAvatarBusy
                                      ? null
                                      : _uploadAvatar,
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: GtColors.surfaceWhite,
                                    disabledForegroundColor: GtColors.roseText
                                        .withValues(alpha: 0.72),
                                    minimumSize: const Size(44, 40),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                    side: BorderSide(
                                      color: GtColors.surfaceWhite.withValues(
                                        alpha: _isAvatarBusy ? 0.25 : 0.45,
                                      ),
                                    ),
                                    backgroundColor: GtColors.surfaceWhite
                                        .withValues(alpha: 0.12),
                                  ),
                                  icon: _avatarBusy == _AvatarBusyState.updating
                                      ? const GtRingSpinner(
                                          size: 16,
                                          color: GtColors.surfaceWhite,
                                          strokeWidth: 2,
                                        )
                                      : const Icon(
                                          Icons.photo_camera_outlined,
                                          size: 16,
                                        ),
                                  label: Text(
                                    _avatarBusy == _AvatarBusyState.updating
                                        ? 'Updating photo…'
                                        : 'Change photo',
                                  ),
                                ),
                                if (user.hasAvatar)
                                  TextButton(
                                    key: const Key(
                                      'profile_remove_avatar_button',
                                    ),
                                    onPressed: _isAvatarBusy
                                        ? null
                                        : _removeAvatar,
                                    style: TextButton.styleFrom(
                                      foregroundColor: GtColors.roseText,
                                      disabledForegroundColor: GtColors.roseText
                                          .withValues(alpha: 0.55),
                                      minimumSize: const Size(44, 40),
                                    ),
                                    child: Text(
                                      _avatarBusy == _AvatarBusyState.removing
                                          ? 'Removing…'
                                          : 'Remove photo',
                                    ),
                                  ),
                              ],
                            ),
                            if (_isAvatarBusy) ...[
                              const SizedBox(height: 10),
                              Semantics(
                                key: const Key('profile_avatar_progress'),
                                liveRegion: true,
                                label: _avatarBusy == _AvatarBusyState.removing
                                    ? 'Removing profile photo'
                                    : 'Updating profile photo',
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const GtRingSpinner(
                                      size: 14,
                                      color: GtColors.surfaceWhite,
                                      strokeWidth: 2,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      _avatarBusy == _AvatarBusyState.removing
                                          ? 'Removing profile photo…'
                                          : 'Updating profile photo…',
                                      style: GtTheme.body(
                                        size: 12,
                                        weight: FontWeight.w600,
                                        color: GtColors.roseText,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: GtColors.surfaceWhite,
                          borderRadius: BorderRadius.circular(
                            GtTheme.radiusCard,
                          ),
                          border: Border.all(color: GtColors.cardBorder),
                        ),
                        child: Column(
                          children: [
                            _ProfileFieldRow(
                              label: 'University ID',
                              value: displayStudentNumber,
                              tabular: true,
                              trailing: hasStudentNumber
                                  ? IconButton(
                                      key: const Key(
                                        'profile_reveal_student_id_button',
                                      ),
                                      tooltip: _revealStudentNumber
                                          ? 'Hide student ID'
                                          : 'Reveal student ID',
                                      onPressed: () {
                                        setState(() {
                                          _revealStudentNumber =
                                              !_revealStudentNumber;
                                        });
                                      },
                                      icon: Icon(
                                        _revealStudentNumber
                                            ? Icons.visibility_off_outlined
                                            : Icons.visibility_outlined,
                                        size: 18,
                                        color: GtColors.burgundy,
                                      ),
                                    )
                                  : null,
                            ),
                            const Divider(height: 18),
                            _ProfileFieldRow(
                              label: 'Faculty',
                              value: _orNotSet(user.faculty),
                            ),
                            const Divider(height: 18),
                            _ProfileFieldRow(
                              label: 'Department',
                              value: _orNotSet(user.department),
                            ),
                            const Divider(height: 18),
                            _ProfileFieldRow(
                              label: 'Academic level',
                              value: _orNotSet(user.academicLevel),
                            ),
                            const Divider(height: 18),
                            _ProfileFieldRow(label: 'Email', value: user.email),
                            const Divider(height: 18),
                            _ProfileFieldRow(
                              label: 'Bio',
                              value: _orNotSet(user.bio),
                            ),
                            const Divider(height: 18),
                            _ProfileFieldRow(
                              label: 'User ID',
                              value: user.id,
                              tabular: true,
                              trailing: IconButton(
                                key: const Key('profile_copy_user_id_button'),
                                tooltip: 'Copy User ID',
                                onPressed: () async {
                                  await Clipboard.setData(
                                    ClipboardData(text: user.id),
                                  );
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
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
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: GtColors.warmSurface,
                          borderRadius: BorderRadius.circular(
                            GtTheme.radiusCard,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'TEAM CONTEXT',
                              style: GtTheme.body(
                                size: 11,
                                weight: FontWeight.w700,
                                color: GtColors.mutedInk,
                                letterSpacing: 1.2,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              team?.name ?? 'No team assigned',
                              style: GtTheme.display(
                                size: 17,
                                weight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              team == null
                                  ? 'Create or join a team to access shared milestones and tasks.'
                                  : '${team.members.length} member${team.members.length == 1 ? '' : 's'} · ${team.supervisorId != null ? 'Supervisor assigned' : 'No supervisor assigned'}',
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
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _orNotSet(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return 'Not set';
    return trimmed;
  }
}

class _SquareIconButton extends StatelessWidget {
  const _SquareIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: GtColors.surfaceWhite,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(GtTheme.radiusControl),
          side: const BorderSide(color: GtColors.cardBorder),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(GtTheme.radiusControl),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, size: 22, color: GtColors.ink),
          ),
        ),
      ),
    );
  }
}

class _ProfileFieldRow extends StatelessWidget {
  const _ProfileFieldRow({
    required this.label,
    required this.value,
    this.tabular = false,
    this.trailing,
  });

  final String label;
  final String value;
  final bool tabular;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 112,
          child: Text(
            label,
            style: GtTheme.body(size: 13, color: GtColors.mutedInk),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: GtTheme.body(
              size: 14,
              weight: FontWeight.w600,
              tabular: tabular,
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}
