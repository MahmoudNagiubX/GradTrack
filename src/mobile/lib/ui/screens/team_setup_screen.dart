import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/network/api_error.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../state/session_controller.dart';
import '../widgets/gt_animations.dart';
import '../widgets/gt_logo.dart';
import '../widgets/gt_states.dart';

/// Team formation empty state shown when an authenticated student has 0 teams.
///
/// Uses `POST /teams` to create a team and provides the student's User ID
/// so an existing team leader can add them via `POST /teams/{team_id}/members`.
class TeamSetupScreen extends StatefulWidget {
  const TeamSetupScreen({super.key, required this.session});

  final SessionController session;

  @override
  State<TeamSetupScreen> createState() => _TeamSetupScreenState();
}

class _TeamSetupScreenState extends State<TeamSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _teamNameController = TextEditingController();
  bool _isBusy = false;
  String? _errorMessage;
  int _shakeTrigger = 0;

  @override
  void dispose() {
    _teamNameController.dispose();
    super.dispose();
  }

  Future<void> _createTeam() async {
    setState(() => _errorMessage = null);
    if (!_formKey.currentState!.validate()) {
      setState(() => _shakeTrigger++);
      return;
    }
    setState(() => _isBusy = true);
    try {
      await widget.session.createTeam(_teamNameController.text);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
        _shakeTrigger++;
      });
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _refreshTeams() async {
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    try {
      await widget.session.refreshTeams();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.session.currentUser;

    return Scaffold(
      backgroundColor: GtColors.offWhite,
      body: SafeArea(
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
              const SizedBox(height: 20),
              Text(
                'Set up your graduation team',
                style: GtTheme.display(size: 28, height: 1.12),
              ),
              const SizedBox(height: 8),
              Text(
                'Hi ${user?.firstName ?? 'there'} — you are not part of a team yet. Create a new team as Team Lead, or share your User ID with your Team Lead to be added.',
                style: GtTheme.body(
                  size: 15,
                  color: GtColors.mutedInk,
                  height: 1.48,
                ),
              ),
              const SizedBox(height: 20),
              if (_errorMessage != null) ...[
                GtShakeError(
                  shakeTrigger: _shakeTrigger,
                  child: GtErrorBanner(message: _errorMessage!),
                ),
                const SizedBox(height: 16),
              ],
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: GtColors.surfaceWhite,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: GtColors.cardBorder),
                ),
                child: GtShakeError(
                  shakeTrigger: _shakeTrigger,
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Create a new team',
                          style: GtTheme.display(size: 18),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Creating a team assigns you as Team Lead for that workspace.',
                          style: GtTheme.body(
                            size: 13,
                            color: GtColors.mutedInk,
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _teamNameController,
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Enter a team name.'
                              : null,
                          decoration: const InputDecoration(
                            labelText: 'Team name',
                            hintText: 'Team Helios',
                          ),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 52,
                          child: FilledButton(
                            onPressed: _isBusy ? null : _createTeam,
                            child: _isBusy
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
                ),
              ),
              const SizedBox(height: 16),
              if (user != null)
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
                      Text(
                        'Joining an existing team?',
                        style: GtTheme.display(size: 16),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Share your User ID below with your Team Lead so they can add you from Team Settings, then tap Check again.',
                        style: GtTheme.body(size: 13, color: GtColors.mutedInk),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: GtColors.offWhite,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: SelectableText(
                                user.id,
                                style: GtTheme.body(
                                  size: 12,
                                  weight: FontWeight.w600,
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
                                  const SnackBar(
                                    content: Text('User ID copied'),
                                  ),
                                );
                              },
                              icon: const Icon(
                                Icons.copy_rounded,
                                size: 18,
                                color: GtColors.burgundy,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _isBusy ? null : _refreshTeams,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Check again'),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
