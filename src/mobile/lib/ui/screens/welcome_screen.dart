import 'package:flutter/material.dart';

import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../state/session_controller.dart';
import '../widgets/gt_animations.dart';
import '../widgets/gt_logo.dart';

/// A01 Welcome entry screen (`ma_welcome.dc.html`):
/// Introduces GradTrack and routes strictly to manual Create Account or Sign In.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: GtColors.offWhite,
      body: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 410,
            child: CustomPaint(painter: _WelcomeWavePainter()),
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 12, 14, 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const GtWordmark(markSize: 28, fontSize: 18),
                      IconButton(
                        tooltip: 'View onboarding',
                        onPressed: session.openOnboarding,
                        icon: const Icon(
                          Icons.help_outline_rounded,
                          color: GtColors.mutedInk,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 10, 22, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GtRiseIn(
                          child: Center(
                            child: SizedBox(
                              width: 240,
                              height: 196,
                              child: CustomPaint(
                                painter: _WelcomeHeroPainter(),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        GtRiseIn(
                          delay: const Duration(milliseconds: 60),
                          child: Text(
                            'GRADTRACK',
                            style: GtTheme.body(
                              size: 12,
                              weight: FontWeight.w700,
                              color: GtColors.burgundy,
                              letterSpacing: 1.4,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        GtRiseIn(
                          delay: const Duration(milliseconds: 110),
                          child: Text.rich(
                            TextSpan(
                              style: GtTheme.display(
                                size: 32,
                                weight: FontWeight.w700,
                                height: 1.12,
                                letterSpacing: -0.025,
                              ),
                              children: const [
                                TextSpan(text: 'Your graduation project, '),
                                TextSpan(
                                  text: 'organized',
                                  style: TextStyle(color: GtColors.burgundy),
                                ),
                                TextSpan(text: ' from start to finish.'),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        GtRiseIn(
                          delay: const Duration(milliseconds: 160),
                          child: Text(
                            'Milestones, team tasks, and supervisor feedback in one workspace.',
                            style: GtTheme.body(
                              size: 15.5,
                              color: GtColors.mutedInk,
                              height: 1.5,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        const GtRiseIn(
                          delay: Duration(milliseconds: 210),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              _WelcomePill(
                                icon: Icons.flag_outlined,
                                label: 'Milestones',
                              ),
                              _WelcomePill(
                                icon: Icons.check_box_outlined,
                                label: 'Tasks',
                              ),
                              _WelcomePill(
                                icon: Icons.verified_outlined,
                                label: 'Reviews',
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 52,
                        child: FilledButton(
                          key: const Key('welcome_get_started_button'),
                          onPressed: () => session.openAuth(register: true),
                          child: const Text('Get started'),
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextButton(
                        key: const Key('welcome_sign_in_button'),
                        onPressed: () => session.openAuth(register: false),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 46),
                        ),
                        child: const Text('I already have an account'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WelcomeWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final wave = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height * 0.72)
      ..cubicTo(
        size.width * 0.78,
        size.height * 0.88,
        size.width * 0.58,
        size.height * 0.72,
        size.width * 0.38,
        size.height * 0.82,
      )
      ..cubicTo(
        size.width * 0.18,
        size.height * 0.92,
        size.width * 0.08,
        size.height,
        0,
        size.height * 0.96,
      )
      ..close();

    canvas.drawPath(
      wave,
      Paint()..color = GtColors.surfaceWhite.withValues(alpha: 0.55),
    );

    final arc = Path()
      ..moveTo(-20, size.height * 0.80)
      ..cubicTo(
        size.width * 0.15,
        size.height * 0.62,
        size.width * 0.30,
        size.height * 0.92,
        size.width * 0.51,
        size.height * 0.72,
      )
      ..cubicTo(
        size.width * 0.74,
        size.height * 0.52,
        size.width * 0.90,
        size.height * 0.48,
        size.width + 24,
        size.height * 0.60,
      );
    canvas.drawPath(
      arc,
      Paint()
        ..color = GtColors.burgundy.withValues(alpha: 0.24)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    canvas.drawCircle(
      Offset(size.width * 0.87, size.height * 0.17),
      46,
      Paint()
        ..color = GtColors.accentCrimson.withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _WelcomeHeroPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 220.0;
    final sy = size.height / 180.0;
    canvas.save();
    canvas.scale(sx, sy);

    // Blush organic backdrop
    final blob = Path()
      ..moveTo(30, 120)
      ..cubicTo(10, 70, 60, 20, 120, 26)
      ..cubicTo(180, 32, 212, 76, 196, 126)
      ..cubicTo(180, 176, 106, 180, 66, 166)
      ..cubicTo(26, 152, 38, 140, 30, 120)
      ..close();
    canvas.drawPath(blob, Paint()..color = GtColors.softBlush);

    // Graduation cap top
    final capTop = Path()
      ..moveTo(50, 78)
      ..lineTo(110, 50)
      ..lineTo(170, 78)
      ..lineTo(110, 106)
      ..close();
    canvas.drawPath(capTop, Paint()..color = GtColors.burgundy);

    // Cap crown
    final capBase = Path()
      ..moveTo(76, 92)
      ..lineTo(76, 116)
      ..quadraticBezierTo(110, 142, 144, 116)
      ..lineTo(144, 92)
      ..lineTo(110, 108)
      ..close();
    canvas.drawPath(capBase, Paint()..color = GtColors.supportingRed);

    // Tassel
    canvas.drawLine(
      const Offset(160, 82),
      const Offset(160, 112),
      Paint()
        ..color = GtColors.accentCrimson
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      const Offset(160, 116),
      6,
      Paint()..color = GtColors.accentCrimson,
    );

    // Winding project path beneath the cap
    final track = Path()
      ..moveTo(38, 150)
      ..cubicTo(72, 148, 82, 128, 110, 128)
      ..cubicTo(138, 128, 148, 148, 184, 142);
    canvas.drawPath(
      track,
      Paint()
        ..color = GtColors.burgundy.withValues(alpha: 0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      const Offset(44, 150),
      5,
      Paint()..color = GtColors.burgundy,
    );
    canvas.drawCircle(
      const Offset(110, 128),
      5.5,
      Paint()..color = GtColors.statusCobalt,
    );
    canvas.drawCircle(
      const Offset(178, 143),
      5,
      Paint()..color = GtColors.statusNavy,
    );

    // Supporting blue sparks/dots
    final arc = Path()
      ..moveTo(24, 40)
      ..quadraticBezierTo(39, 18, 54, 40);
    canvas.drawPath(
      arc,
      Paint()
        ..color = GtColors.statusCornflower
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      const Offset(196, 34),
      6,
      Paint()..color = GtColors.statusNavy,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _WelcomePill extends StatelessWidget {
  const _WelcomePill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: GtColors.surfaceWhite,
        borderRadius: BorderRadius.circular(GtTheme.radiusPill),
        border: Border.all(color: GtColors.cardBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: GtColors.burgundy),
          const SizedBox(width: 6),
          Text(label, style: GtTheme.body(size: 12.5, weight: FontWeight.w600)),
        ],
      ),
    );
  }
}
