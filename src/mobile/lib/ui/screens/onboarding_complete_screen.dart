import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/motion/gt_motion.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../widgets/gt_animations.dart';
import '../widgets/gt_states.dart';

/// A25 Onboarding complete celebration screen (`m_ready.dc.html`).
class OnboardingCompleteScreen extends StatefulWidget {
  const OnboardingCompleteScreen({
    super.key,
    required this.displayName,
    required this.teamName,
    required this.isTeamLeader,
    required this.onContinue,
  });

  final String displayName;
  final String teamName;
  final bool isTeamLeader;
  final VoidCallback onContinue;

  @override
  State<OnboardingCompleteScreen> createState() =>
      _OnboardingCompleteScreenState();
}

class _OnboardingCompleteScreenState extends State<OnboardingCompleteScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2100),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _replay() {
    if (GtMotion.reduceMotion(context)) return;
    _controller.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = GtMotion.reduceMotion(context);
    final firstName = widget.displayName.trim().split(RegExp(r'\s+')).first;
    final initials = GtInitialsAvatar.initialsFor(widget.displayName);

    return Scaffold(
      backgroundColor: GtColors.offWhite,
      body: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 360,
            child: CustomPaint(painter: _ReadyBurgundyHeaderPainter()),
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 290,
                  child: Center(
                    child: AnimatedBuilder(
                      animation: _controller,
                      builder: (context, _) {
                        final t = reduce ? 1.0 : _controller.value;
                        final ringT = GtMotion.draw.transform(
                          ((t - 0.05) / 0.45).clamp(0.0, 1.0),
                        );
                        final avatarPop = reduce
                            ? 1.0
                            : GtMotion.settle
                                  .transform((t / 0.25).clamp(0.0, 1.0))
                                  .clamp(0.0, 1.12);
                        final badgePop = reduce
                            ? 1.0
                            : GtMotion.settle
                                  .transform(
                                    ((t - 0.48) / 0.22).clamp(0.0, 1.0),
                                  )
                                  .clamp(0.0, 1.12);
                        final burstT = ((t - 0.42) / 0.55).clamp(0.0, 1.0);

                        return SizedBox(
                          width: 220,
                          height: 220,
                          child: CustomPaint(
                            painter: _CelebrationRingPainter(
                              ringProgress: ringT,
                              avatarScale: avatarPop,
                              badgeScale: badgePop,
                              burstProgress: reduce ? 0.0 : burstT,
                              initials: initials,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(26, 8, 26, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GtRiseIn(
                          delay: const Duration(milliseconds: 220),
                          child: Text(
                            'ALL SET',
                            style: GtTheme.body(
                              size: 12,
                              weight: FontWeight.w700,
                              color: GtColors.burgundy,
                              letterSpacing: 1.6,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        GtRiseIn(
                          delay: const Duration(milliseconds: 280),
                          child: Text(
                            'You\'re ready, $firstName!',
                            style: GtTheme.display(size: 32, height: 1.1),
                          ),
                        ),
                        const SizedBox(height: 8),
                        GtRiseIn(
                          delay: const Duration(milliseconds: 340),
                          child: Text(
                            'Your profile is ready and you\'re part of ${widget.teamName}.',
                            style: GtTheme.body(
                              size: 15,
                              color: GtColors.mutedInk,
                              height: 1.48,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        const GtRiseIn(
                          delay: Duration(milliseconds: 400),
                          child: _CheckRow(label: 'Account created'),
                        ),
                        const SizedBox(height: 10),
                        const GtRiseIn(
                          delay: Duration(milliseconds: 470),
                          child: _CheckRow(label: 'Profile ready'),
                        ),
                        const SizedBox(height: 10),
                        GtRiseIn(
                          delay: const Duration(milliseconds: 540),
                          child: _CheckRow(
                            label: 'Joined ${widget.teamName}',
                            badge: widget.isTeamLeader ? 'Team Lead' : 'Member',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
                  child: Column(
                    children: [
                      SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: FilledButton(
                          onPressed: widget.onContinue,
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('Go to my workspace'),
                              SizedBox(width: 8),
                              Icon(Icons.arrow_forward_rounded, size: 18),
                            ],
                          ),
                        ),
                      ),
                      if (!reduce)
                        TextButton(
                          onPressed: _replay,
                          style: TextButton.styleFrom(
                            foregroundColor: GtColors.mutedInk,
                          ),
                          child: const Text('Replay celebration'),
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

class _CheckRow extends StatelessWidget {
  const _CheckRow({required this.label, this.badge});

  final String label;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: GtColors.surfaceWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: GtColors.cardBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: const BoxDecoration(
              color: GtColors.statusBlueBg,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.check_rounded,
              size: 16,
              color: GtColors.statusNavy,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: GtTheme.body(size: 15, weight: FontWeight.w600),
            ),
          ),
          if (badge != null)
            GtStatusChip(
              label: badge!,
              foreground: GtColors.burgundy,
              background: GtColors.softBlush,
              icon: Icons.verified_user_outlined,
            ),
        ],
      ),
    );
  }
}

class _ReadyBurgundyHeaderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height * 0.78)
      ..cubicTo(
        size.width * 0.78,
        size.height * 0.94,
        size.width * 0.58,
        size.height * 0.78,
        size.width * 0.38,
        size.height * 0.88,
      )
      ..cubicTo(
        size.width * 0.16,
        size.height * 0.98,
        size.width * 0.08,
        size.height,
        0,
        size.height * 0.96,
      )
      ..close();
    canvas.drawPath(p, Paint()..color = GtColors.burgundy);
    final arc = Path()
      ..moveTo(-20, size.height * 0.84)
      ..cubicTo(
        size.width * 0.16,
        size.height * 0.66,
        size.width * 0.30,
        size.height * 0.96,
        size.width * 0.52,
        size.height * 0.78,
      )
      ..cubicTo(
        size.width * 0.76,
        size.height * 0.56,
        size.width * 0.92,
        size.height * 0.58,
        size.width + 24,
        size.height * 0.68,
      );
    canvas.drawPath(
      arc,
      Paint()
        ..color = GtColors.offWhite.withValues(alpha: 0.2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CelebrationRingPainter extends CustomPainter {
  const _CelebrationRingPainter({
    required this.ringProgress,
    required this.avatarScale,
    required this.badgeScale,
    required this.burstProgress,
    required this.initials,
  });

  final double ringProgress;
  final double avatarScale;
  final double badgeScale;
  final double burstProgress;
  final String initials;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    if (burstProgress > 0 && burstProgress < 1) {
      const offsets = <Offset>[
        Offset(-110, -82),
        Offset(100, -90),
        Offset(-126, 18),
        Offset(124, 10),
        Offset(-64, -120),
        Offset(56, -124),
        Offset(90, 96),
        Offset(-96, 88),
      ];
      const colors = <Color>[
        GtColors.offWhite,
        GtColors.statusCornflower,
        GtColors.roseText,
        GtColors.offWhite,
      ];
      final opacity = (1.0 - burstProgress).clamp(0.0, 1.0);
      for (var i = 0; i < offsets.length; i++) {
        final pos = center + offsets[i] * burstProgress;
        canvas.drawCircle(
          pos,
          4.5,
          Paint()..color = colors[i % colors.length].withValues(alpha: opacity),
        );
      }
    }

    canvas.drawCircle(
      center,
      84,
      Paint()
        ..color = GtColors.offWhite.withValues(alpha: 0.25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10,
    );

    if (ringProgress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: 84),
        -math.pi / 4,
        -7 * math.pi / 4 * ringProgress,
        false,
        Paint()
          ..color = GtColors.offWhite
          ..style = PaintingStyle.stroke
          ..strokeWidth = 10
          ..strokeCap = StrokeCap.round,
      );
    }

    if (avatarScale > 0) {
      canvas.drawCircle(
        center,
        62 * avatarScale,
        Paint()..color = GtColors.offWhite,
      );
      if (avatarScale > 0.5) {
        final tp = TextPainter(
          text: TextSpan(
            text: initials,
            style: GtTheme.display(
              size: 40,
              weight: FontWeight.w800,
              color: GtColors.burgundy,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
      }
    }

    if (badgeScale > 0) {
      final badgeCenter = center + const Offset(58, 58);
      canvas.drawCircle(
        badgeCenter,
        22 * badgeScale,
        Paint()..color = GtColors.statusNavy,
      );
      canvas.drawCircle(
        badgeCenter,
        22 * badgeScale,
        Paint()
          ..color = GtColors.offWhite
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4,
      );
      if (badgeScale > 0.6) {
        final p = Path()
          ..moveTo(badgeCenter.dx - 10, badgeCenter.dy)
          ..lineTo(badgeCenter.dx - 3, badgeCenter.dy + 7)
          ..lineTo(badgeCenter.dx + 10, badgeCenter.dy - 7);
        canvas.drawPath(
          p,
          Paint()
            ..color = GtColors.surfaceWhite
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3.5
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CelebrationRingPainter oldDelegate) {
    return oldDelegate.ringProgress != ringProgress ||
        oldDelegate.avatarScale != avatarScale ||
        oldDelegate.badgeScale != badgeScale ||
        oldDelegate.burstProgress != burstProgress;
  }
}
