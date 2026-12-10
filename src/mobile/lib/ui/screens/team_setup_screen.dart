import 'package:flutter/material.dart';

import '../../core/network/api_error.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../state/session_controller.dart';
import '../widgets/gt_animations.dart';
import '../widgets/gt_illustrations.dart';
import '../widgets/gt_logo.dart';
import '../widgets/gt_states.dart';

class TeamSetupScreen extends StatefulWidget {
  const TeamSetupScreen({super.key, required this.session});

  final SessionController session;

  @override
  State<TeamSetupScreen> createState() => _TeamSetupScreenState();
}

class _TeamSetupScreenState extends State<TeamSetupScreen> {
  final _teamNameController = TextEditingController();
  final _invitationCodeController = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _teamNameController.dispose();
    _invitationCodeController.dispose();
    super.dispose();
  }

  Future<void> _createTeam() async {
    final name = _teamNameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a team name.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.session.createTeam(name);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _joinTeam() async {
    final code = _invitationCodeController.text.trim();
    if (code.isEmpty) {
      setState(() => _error = 'Enter the invitation code.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.session.redeemTeamInvitation(code);
      _invitationCodeController.clear();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.session.currentUser;
    final isStudent = user?.isStudent == true;
    final title = isStudent ? 'Set up your team' : 'Join an assigned team';

    return Scaffold(
      backgroundColor: GtColors.offWhite,
      body: Stack(
        children: [
          const Positioned.fill(
            child: GtCanvasBackdrop(variant: GtCanvasVariant.team),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const GtWordmark(markSize: 30, fontSize: 19),
                      TextButton(
                        onPressed: widget.session.signOut,
                        child: const Text('Sign out'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const GtRiseIn(
                    child: Center(
                      child: GtEmptyIllustration(
                        kind: GtEmptyArtKind.team,
                        size: 132,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    isStudent ? 'TEAM SETUP' : 'SUPERVISOR',
                    style: GtTheme.body(
                      size: 12,
                      weight: FontWeight.w700,
                      color: GtColors.burgundy,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(title, style: GtTheme.display(size: 27, height: 1.12)),
                  const SizedBox(height: 6),
                  Text(
                    isStudent
                        ? 'Hi ${user?.firstName ?? 'there'} — create a team or join with an invitation.'
                        : 'Hi ${user?.firstName ?? 'there'} — use the code shared by a Team Leader.',
                    style: GtTheme.body(
                      size: 14.5,
                      color: GtColors.mutedInk,
                      height: 1.45,
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    GtErrorBanner(message: _error!),
                  ],
                  if (isStudent) ...[
                    const SizedBox(height: 18),
                    _SetupCard(
                      icon: Icons.group_add_outlined,
                      title: 'Create a new team',
                      subtitle: 'You will become its Team Leader.',
                      child: Column(
                        children: [
                          TextField(
                            controller: _teamNameController,
                            decoration: const InputDecoration(
                              labelText: 'Team name',
                              hintText: 'Team Helios',
                            ),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: _busy ? null : _createTeam,
                              child: _busy
                                  ? const GtRingSpinner(
                                      size: 20,
                                      color: GtColors.surfaceWhite,
                                    )
                                  : const Text('Create team'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  _SetupCard(
                    icon: Icons.vpn_key_outlined,
                    title: isStudent ? 'Join a team' : 'Connect to a team',
                    subtitle: 'Invitation codes are single-use and expire in 30 days.',
                    child: Column(
                      children: [
                        TextField(
                          key: const Key('team_invitation_code_field'),
                          controller: _invitationCodeController,
                          textCapitalization: TextCapitalization.none,
                          decoration: const InputDecoration(
                            labelText: 'Invitation code',
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _busy ? null : _joinTeam,
                            icon: const Icon(Icons.link_rounded),
                            label: Text(
                              _busy
                                  ? 'Joining…'
                                  : isStudent
                                  ? 'Join team'
                                  : 'Join as Supervisor',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SetupCard extends StatelessWidget {
  const _SetupCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.child,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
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
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: GtColors.softBlush,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 20, color: GtColors.burgundy),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: GtTheme.display(size: 18)),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: GtTheme.body(size: 13, color: GtColors.mutedInk),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        child,
      ],
    ),
  );
}
