import 'package:flutter/material.dart';

import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../state/session_controller.dart';
import '../widgets/gt_animations.dart';
import '../widgets/gt_illustrations.dart';
import '../widgets/gt_logo.dart';
import '../widgets/gt_states.dart';

/// Fallback for an account role this application does not recognize.
class UnsupportedRoleScreen extends StatelessWidget {
  const UnsupportedRoleScreen({super.key, required this.session});

  final SessionController session;

  String _roleLabel(String? role) {
    switch (role) {
      default:
        return 'Unsupported account';
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = session.currentUser;

    return Scaffold(
      backgroundColor: GtColors.offWhite,
      body: Stack(
        children: [
          const Positioned.fill(
            child: GtCanvasBackdrop(variant: GtCanvasVariant.auth),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      const GtWordmark(markSize: 30, fontSize: 19),
                      GtStatusChip(
                        label: _roleLabel(user?.systemRole),
                        foreground: GtColors.statusNavy,
                        background: GtColors.statusBlueBg,
                        icon: Icons.admin_panel_settings_outlined,
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  GtRiseIn(
                    child: Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: GtColors.surfaceWhite,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: GtColors.cardBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Center(
                            child: GtEmptyIllustration(
                              kind: GtEmptyArtKind.webCompanion,
                              size: 148,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'GRADTRACK MOBILE COMPANION',
                            style: GtTheme.body(
                              size: 12,
                              weight: FontWeight.w700,
                              color: GtColors.burgundy,
                              letterSpacing: 1.4,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'This account cannot continue',
                            style: GtTheme.display(size: 26, height: 1.15),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Sign in with a Student or Supervisor account to continue.',
                            style: GtTheme.body(
                              size: 15,
                              color: GtColors.mutedInk,
                              height: 1.5,
                            ),
                          ),
                          if (user != null) ...[
                            const SizedBox(height: 16),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: GtColors.offWhite,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: GtColors.cardBorder),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    user.displayName,
                                    style: GtTheme.body(
                                      size: 15,
                                      weight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    user.email,
                                    style: GtTheme.body(
                                      size: 13,
                                      color: GtColors.mutedInk,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    height: 54,
                    child: FilledButton.icon(
                      key: const Key('unsupported_role_sign_out_button'),
                      onPressed: () => session.signOut(),
                      icon: const Icon(Icons.logout_rounded, size: 18),
                      label: const Text('Sign out'),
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
