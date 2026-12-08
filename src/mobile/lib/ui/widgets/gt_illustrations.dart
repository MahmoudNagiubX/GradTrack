import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/motion/gt_motion.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';

/// Decorative curved road and concentric rings for the Splash screen (`m_splash.dc.html`).
class SplashRoadBackground extends StatelessWidget {
  const SplashRoadBackground({super.key, required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _SplashRoadPainter(progress: progress),
      child: const SizedBox.expand(),
    );
  }
}

class _SplashRoadPainter extends CustomPainter {
  const _SplashRoadPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 412.0;
    final sy = size.height / 915.0;
    canvas.save();
    canvas.scale(sx, sy);

    // Subtle background rings
    canvas.drawCircle(
      const Offset(206, 400),
      190,
      Paint()
        ..color = GtColors.offWhite.withValues(alpha: 0.07)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.drawCircle(
      const Offset(206, 400),
      260,
      Paint()
        ..color = GtColors.offWhite.withValues(alpha: 0.05)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // Bottom winding project road
    final roadPath = Path()
      ..moveTo(-20, 700)
      ..cubicTo(60, 640, 120, 760, 206, 700)
      ..cubicTo(292, 640, 350, 620, 432, 680);

    final roadT = ((progress - 0.25) / 0.65).clamp(0.0, 1.0);
    if (roadT > 0) {
      final metric = roadPath.computeMetrics().first;
      final drawn = metric.extractPath(
        0,
        metric.length * GtMotion.draw.transform(roadT),
      );
      canvas.drawPath(
        drawn,
        Paint()
          ..color = GtColors.offWhite.withValues(alpha: 0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round,
      );
    }

    const nodes = <Offset>[
      Offset(22, 676),
      Offset(66, 660),
      Offset(110, 682),
      Offset(158, 714),
      Offset(206, 700),
      Offset(254, 672),
      Offset(302, 652),
      Offset(350, 654),
      Offset(394, 670),
    ];

    for (var i = 0; i < nodes.length; i++) {
      final isLit = i <= 4;
      final litT = ((progress - (0.38 + i * 0.06)) / 0.16).clamp(0.0, 1.0);
      final alpha = isLit ? (0.18 + 0.82 * litT) : 0.18;
      canvas.drawCircle(
        nodes[i],
        6,
        Paint()..color = GtColors.offWhite.withValues(alpha: alpha),
      );
    }

    final ringT = ((progress - 0.72) / 0.24).clamp(0.0, 1.0);
    if (ringT > 0) {
      final s = GtMotion.settle.transform(ringT).clamp(0.0, 1.2);
      canvas.drawCircle(
        const Offset(206, 700),
        13 * s,
        Paint()
          ..color = GtColors.offWhite
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SplashRoadPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

/// CustomPainter illustrations for the 3-step onboarding (`m_onboarding.dc.html`).
class OnboardingIllustration extends StatelessWidget {
  const OnboardingIllustration({
    super.key,
    required this.step,
    required this.progress,
  });

  final int step;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: CustomPaint(
        painter: _OnboardingPainter(step: step, progress: progress),
      ),
    );
  }
}

class _OnboardingPainter extends CustomPainter {
  const _OnboardingPainter({required this.step, required this.progress});

  final int step;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height) / 360.0;
    canvas.save();
    canvas.translate((size.width - 360 * s) / 2, (size.height - 360 * s) / 2);
    canvas.scale(s, s);

    // Blush circular backdrop shared by all 3 illustrations
    canvas.drawCircle(
      const Offset(180, 190),
      150,
      Paint()..color = GtColors.softBlush,
    );

    if (step == 0) {
      _paintPlanStep(canvas);
    } else if (step == 1) {
      _paintCollaborateStep(canvas);
    } else {
      _paintSubmitStep(canvas);
    }

    canvas.restore();
  }

  void _paintPlanStep(Canvas canvas) {
    final road = Path()
      ..moveTo(40, 300)
      ..cubicTo(90, 300, 70, 230, 130, 228)
      ..cubicTo(190, 226, 200, 270, 236, 226)
      ..cubicTo(272, 182, 210, 150, 260, 140)
      ..cubicTo(310, 130, 320, 120, 316, 70);

    canvas.drawPath(
      road,
      Paint()
        ..color = GtColors.cardBorder
        ..style = PaintingStyle.stroke
        ..strokeWidth = 22
        ..strokeCap = StrokeCap.round,
    );

    final roadT = GtMotion.draw.transform(progress.clamp(0.0, 1.0));
    final metric = road.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * roadT),
      Paint()
        ..color = GtColors.burgundy
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );

    final startPop = _pop(0.15);
    canvas.drawCircle(
      const Offset(40, 300),
      9 * startPop,
      Paint()..color = GtColors.burgundy,
    );

    _drawFlag(canvas, const Offset(96, 262), GtColors.burgundy, _pop(0.28));
    _drawFlag(canvas, const Offset(150, 236), GtColors.burgundy, _pop(0.38));
    _drawFlag(canvas, const Offset(214, 248), GtColors.burgundy, _pop(0.48));
    _drawFlag(
      canvas,
      const Offset(240, 176),
      GtColors.statusCobalt,
      _pop(0.58),
    );
    _drawFlag(
      canvas,
      const Offset(296, 128),
      GtColors.surfaceWhite,
      _pop(0.68),
      border: GtColors.outlineInk,
    );

    // Graduation cap at destination
    final capPop = _pop(0.76);
    if (capPop > 0) {
      canvas.save();
      canvas.translate(316, 69);
      canvas.scale(capPop, capPop);
      canvas.translate(-316, -69);
      final capTop = Path()
        ..moveTo(286, 62)
        ..lineTo(316, 48)
        ..lineTo(346, 62)
        ..lineTo(316, 76)
        ..close();
      canvas.drawPath(capTop, Paint()..color = GtColors.ink);
      final capBase = Path()
        ..moveTo(300, 69)
        ..lineTo(300, 81)
        ..quadraticBezierTo(316, 92, 332, 81)
        ..lineTo(332, 69)
        ..lineTo(316, 76)
        ..close();
      canvas.drawPath(capBase, Paint()..color = GtColors.deepBurgundy);
      canvas.drawLine(
        const Offset(340, 64),
        const Offset(340, 82),
        Paint()
          ..color = GtColors.accentCrimson
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(
        const Offset(340, 85),
        4,
        Paint()..color = GtColors.accentCrimson,
      );
      canvas.restore();
    }

    // Floating Stage card
    final cardT = _rise(0.68);
    if (cardT > 0) {
      canvas.save();
      canvas.translate(0, 16 * (1 - cardT));
      final rrect = RRect.fromRectAndRadius(
        const Rect.fromLTWH(28, 84, 156, 58),
        const Radius.circular(16),
      );
      canvas.drawRRect(
        rrect,
        Paint()..color = GtColors.surfaceWhite.withValues(alpha: cardT),
      );
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = GtColors.cardBorder.withValues(alpha: cardT)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      _drawText(
        canvas,
        'PROJECT ROAD',
        const Offset(42, 95),
        GtTheme.body(
          size: 10,
          weight: FontWeight.w700,
          color: GtColors.mutedInk.withValues(alpha: cardT),
          letterSpacing: 1.1,
        ),
      );
      _drawText(
        canvas,
        'Milestones & Dates',
        const Offset(42, 113),
        GtTheme.display(
          size: 14,
          weight: FontWeight.w800,
          color: GtColors.ink.withValues(alpha: cardT),
        ),
      );
      canvas.restore();
    }

    // Accent dots matching m_onboarding.dc.html
    final dotBlue = _pop(0.82);
    if (dotBlue > 0) {
      canvas.drawCircle(
        const Offset(296, 80),
        6 * dotBlue,
        Paint()..color = GtColors.statusCornflower,
      );
    }
    final dotRed = _pop(0.88);
    if (dotRed > 0) {
      canvas.drawCircle(
        const Offset(318, 110),
        4 * dotRed,
        Paint()..color = GtColors.accentCrimson,
      );
    }
  }

  void _paintCollaborateStep(Canvas canvas) {
    final linkT = GtMotion.draw.transform(
      ((progress - 0.35) / 0.4).clamp(0, 1),
    );
    if (linkT > 0) {
      final p1 = Path()
        ..moveTo(180, 120)
        ..cubicTo(120, 150, 90, 190, 76, 262);
      final p2 = Path()
        ..moveTo(180, 120)
        ..cubicTo(240, 150, 270, 190, 284, 262);
      for (final p in [p1, p2]) {
        final m = p.computeMetrics().first;
        canvas.drawPath(
          m.extractPath(0, m.length * linkT),
          Paint()
            ..color = GtColors.burgundy.withValues(alpha: 0.45)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    }

    // Top completed card
    final topT = _rise(0.05);
    if (topT > 0) {
      _drawMiniTaskCard(
        canvas,
        rect: const Rect.fromLTWH(92, 54, 176, 64),
        checked: true,
        accent: GtColors.cardBorder,
        opacity: topT,
        offsetY: 14 * (1 - topT),
      );
    }
    final leftT = _rise(0.2);
    if (leftT > 0) {
      _drawMiniTaskCard(
        canvas,
        rect: const Rect.fromLTWH(40, 140, 132, 56),
        checked: false,
        accent: GtColors.softBlush,
        opacity: leftT,
        offsetY: 14 * (1 - leftT),
      );
    }
    final rightT = _rise(0.32);
    if (rightT > 0) {
      _drawMiniTaskCard(
        canvas,
        rect: const Rect.fromLTWH(188, 140, 132, 56),
        checked: false,
        accent: GtColors.statusBlueBg,
        opacity: rightT,
        offsetY: 14 * (1 - rightT),
      );
    }

    const avatars = <(Offset, Color, String, double)>[
      (Offset(76, 282), GtColors.burgundy, 'MA', 0.50),
      (Offset(146, 296), GtColors.statusNavy, 'NE', 0.58),
      (Offset(214, 296), GtColors.deepBurgundy, 'YH', 0.66),
      (Offset(284, 282), GtColors.statusCobalt, 'KF', 0.74),
    ];

    for (final a in avatars) {
      final s = _pop(a.$4);
      if (s <= 0) continue;
      canvas.drawCircle(a.$1, 26 * s, Paint()..color = a.$2);
      if (s > 0.6) {
        _drawCenteredText(
          canvas,
          a.$3,
          a.$1,
          GtTheme.body(
            size: 15,
            weight: FontWeight.w700,
            color: GtColors.surfaceWhite,
          ),
        );
      }
    }
  }

  void _paintSubmitStep(Canvas canvas) {
    final docT = _rise(0.08);
    if (docT > 0) {
      canvas.save();
      canvas.translate(0, 16 * (1 - docT));
      final doc = RRect.fromRectAndRadius(
        const Rect.fromLTWH(92, 66, 160, 242),
        const Radius.circular(14),
      );
      canvas.drawRRect(doc, Paint()..color = GtColors.surfaceWhite);
      canvas.drawRRect(
        doc,
        Paint()
          ..color = GtColors.cardBorder
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      // Folded document corner matching m_onboarding.dc.html
      final fold = Path()
        ..moveTo(212, 66)
        ..lineTo(212, 94)
        ..arcToPoint(
          const Offset(224, 106),
          radius: const Radius.circular(12),
          clockwise: false,
        )
        ..lineTo(252, 106)
        ..close();
      canvas.drawPath(fold, Paint()..color = GtColors.warmSurface);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(114, 96, 76, 10),
          const Radius.circular(5),
        ),
        Paint()..color = GtColors.ink,
      );
      for (final y in [118.0, 134.0, 150.0]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(114, y, 110, 7),
            const Radius.circular(3.5),
          ),
          Paint()..color = GtColors.cardBorder,
        );
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(114, 176, 54, 40),
          const Radius.circular(8),
        ),
        Paint()..color = GtColors.statusBlueBg,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(176, 176, 54, 40),
          const Radius.circular(8),
        ),
        Paint()..color = GtColors.softBlush,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(114, 258, 44, 22),
          const Radius.circular(11),
        ),
        Paint()..color = GtColors.softBlush,
      );
      _drawCenteredText(
        canvas,
        'v2',
        const Offset(136, 269),
        GtTheme.body(
          size: 11,
          weight: FontWeight.w700,
          color: GtColors.burgundy,
        ),
      );
      canvas.restore();
    }

    // Approved seal stamp
    final stampT = ((progress - 0.55) / 0.35).clamp(0.0, 1.0);
    if (stampT > 0) {
      final eased = GtMotion.standard.transform(stampT);
      final scale = 1.75 - 0.75 * eased;
      final angle = (-24 + 12 * eased) * math.pi / 180.0;
      canvas.save();
      canvas.translate(246, 246);
      canvas.rotate(angle);
      canvas.scale(scale, scale);
      canvas.drawCircle(
        Offset.zero,
        54,
        Paint()..color = GtColors.surfaceWhite.withValues(alpha: eased),
      );
      canvas.drawCircle(
        Offset.zero,
        54,
        Paint()
          ..color = GtColors.statusNavy.withValues(alpha: eased)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
      canvas.drawCircle(
        Offset.zero,
        45,
        Paint()
          ..color = GtColors.statusNavy.withValues(alpha: 0.45 * eased)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      final check = Path()
        ..moveTo(-20, -2)
        ..lineTo(-7, 11)
        ..lineTo(18, -16);
      canvas.drawPath(
        check,
        Paint()
          ..color = GtColors.statusNavy.withValues(alpha: eased)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      _drawCenteredText(
        canvas,
        'APPROVED',
        const Offset(0, 32),
        GtTheme.body(
          size: 9,
          weight: FontWeight.w800,
          color: GtColors.statusNavy.withValues(alpha: eased),
          letterSpacing: 1.4,
        ),
      );
      canvas.restore();
    }

    // Upload badge
    final badgePop = _pop(0.75);
    if (badgePop > 0) {
      canvas.save();
      canvas.translate(62, 82);
      canvas.scale(badgePop, badgePop);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-22, -22, 44, 44),
          const Radius.circular(14),
        ),
        Paint()..color = GtColors.burgundy,
      );
      final arrow = Path()
        ..moveTo(-9, 0)
        ..lineTo(9, 0)
        ..moveTo(2, -7)
        ..lineTo(9, 0)
        ..lineTo(2, 7);
      canvas.drawPath(
        arrow,
        Paint()
          ..color = GtColors.surfaceWhite
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.restore();
    }

    // Accent dots matching m_onboarding.dc.html
    final dotBlue = _pop(0.82);
    if (dotBlue > 0) {
      canvas.drawCircle(
        const Offset(296, 80),
        6 * dotBlue,
        Paint()..color = GtColors.statusCornflower,
      );
    }
    final dotRed = _pop(0.88);
    if (dotRed > 0) {
      canvas.drawCircle(
        const Offset(318, 110),
        4 * dotRed,
        Paint()..color = GtColors.accentCrimson,
      );
    }
  }

  void _drawMiniTaskCard(
    Canvas canvas, {
    required Rect rect,
    required bool checked,
    required Color accent,
    required double opacity,
    required double offsetY,
  }) {
    canvas.save();
    canvas.translate(0, offsetY);
    final rr = RRect.fromRectAndRadius(rect, const Radius.circular(14));
    canvas.drawRRect(
      rr,
      Paint()..color = GtColors.surfaceWhite.withValues(alpha: opacity),
    );
    canvas.drawRRect(
      rr,
      Paint()
        ..color = GtColors.cardBorder.withValues(alpha: opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    final boxRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(rect.left + 14, rect.top + 16, 20, 20),
      const Radius.circular(6),
    );
    if (checked) {
      canvas.drawRRect(boxRect, Paint()..color = GtColors.burgundy);
      final p = Path()
        ..moveTo(rect.left + 19, rect.top + 26)
        ..lineTo(rect.left + 23, rect.top + 30)
        ..lineTo(rect.left + 30, rect.top + 22);
      canvas.drawPath(
        p,
        Paint()
          ..color = GtColors.surfaceWhite
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    } else {
      canvas.drawRRect(
        boxRect,
        Paint()
          ..color = GtColors.outlineInk
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(rect.left + 44, rect.top + 18, rect.width - 60, 7),
        const Radius.circular(3.5),
      ),
      Paint()..color = GtColors.ink,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          rect.left + 44,
          rect.top + 31,
          (rect.width - 60) * 0.62,
          6,
        ),
        const Radius.circular(3),
      ),
      Paint()..color = accent,
    );
    canvas.restore();
  }

  void _drawFlag(
    Canvas canvas,
    Offset base,
    Color fill,
    double scale, {
    Color? border,
  }) {
    if (scale <= 0) return;
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.scale(scale, scale);
    canvas.drawLine(
      Offset.zero,
      const Offset(0, -26),
      Paint()
        ..color = GtColors.ink
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round,
    );
    final flag = Path()
      ..moveTo(0, -26)
      ..lineTo(20, -26)
      ..lineTo(14, -19)
      ..lineTo(20, -12)
      ..lineTo(0, -12)
      ..close();
    canvas.drawPath(flag, Paint()..color = fill);
    if (border != null) {
      canvas.drawPath(
        flag,
        Paint()
          ..color = border
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
    canvas.restore();
  }

  double _pop(double start) {
    final t = ((progress - start) / 0.25).clamp(0.0, 1.0);
    if (t <= 0) return 0;
    return GtMotion.settle.transform(t).clamp(0.0, 1.15);
  }

  double _rise(double start) {
    final t = ((progress - start) / 0.3).clamp(0.0, 1.0);
    return GtMotion.standard.transform(t).clamp(0.0, 1.0);
  }

  void _drawText(Canvas canvas, String text, Offset offset, TextStyle style) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, offset);
  }

  void _drawCenteredText(
    Canvas canvas,
    String text,
    Offset center,
    TextStyle style,
  ) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _OnboardingPainter oldDelegate) {
    return oldDelegate.step != step || oldDelegate.progress != progress;
  }
}

/// Animated navy seal stamp matching `m_approved.dc.html`.
class ApprovedSealStamp extends StatefulWidget {
  const ApprovedSealStamp({
    super.key,
    this.size = 188,
    this.label = 'GRADTRACK · APPROVED',
  });

  final double size;
  final String label;

  @override
  State<ApprovedSealStamp> createState() => _ApprovedSealStampState();
}

class _ApprovedSealStampState extends State<ApprovedSealStamp>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = GtMotion.reduceMotion(context);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = reduce ? 1.0 : _controller.value;
        final stampT = ((t - 0.15) / 0.5).clamp(0.0, 1.0);
        final eased = GtMotion.standard.transform(stampT);
        final scale = reduce ? 1.0 : (2.0 - 1.0 * eased);
        final angleDeg = reduce ? -8.0 : (-28.0 + 20.0 * eased);
        final checkT = reduce
            ? 1.0
            : GtMotion.draw.transform(((t - 0.65) / 0.35).clamp(0.0, 1.0));

        return Opacity(
          opacity: reduce ? 1.0 : eased.clamp(0.0, 1.0),
          child: Transform.rotate(
            angle: angleDeg * math.pi / 180.0,
            child: Transform.scale(
              scale: scale,
              child: SizedBox(
                width: widget.size,
                height: widget.size,
                child: CustomPaint(
                  painter: _ApprovedSealPainter(
                    checkProgress: checkT,
                    label: widget.label,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ApprovedSealPainter extends CustomPainter {
  const _ApprovedSealPainter({
    required this.checkProgress,
    required this.label,
  });

  final double checkProgress;
  final String label;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height) / 200.0;
    canvas.save();
    canvas.scale(s, s);

    canvas.drawCircle(
      const Offset(100, 100),
      92,
      Paint()..color = GtColors.offWhite,
    );

    // Dashed inner circle
    const dashCount = 48;
    for (var i = 0; i < dashCount; i += 2) {
      final a1 = (i / dashCount) * 2 * math.pi;
      final a2 = ((i + 1) / dashCount) * 2 * math.pi;
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(100, 100), radius: 80),
        a1,
        a2 - a1,
        false,
        Paint()
          ..color = GtColors.statusNavy
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }

    // Curved arc text along the top of the seal inside the dashed border.
    _paintArcLabel(canvas, label);

    canvas.drawCircle(
      const Offset(100, 114),
      36,
      Paint()..color = GtColors.statusNavy,
    );

    if (checkProgress > 0) {
      final check = Path()
        ..moveTo(84, 114)
        ..lineTo(95, 125)
        ..lineTo(117, 101);
      final metric = check.computeMetrics().first;
      canvas.drawPath(
        metric.extractPath(0, metric.length * checkProgress),
        Paint()
          ..color = GtColors.surfaceWhite
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    canvas.restore();
  }

  void _paintArcLabel(Canvas canvas, String text) {
    if (text.isEmpty) return;
    const arcRadius = 61.0;
    const center = Offset(100, 100);
    const letterGap = 1.8;
    final style = GtTheme.body(
      size: 11.0,
      weight: FontWeight.w800,
      color: GtColors.statusNavy,
    );
    final painters = <TextPainter>[];
    final widths = <double>[];
    var totalWidth = 0.0;
    for (final rune in text.runes) {
      final ch = String.fromCharCode(rune);
      final tp = TextPainter(
        text: TextSpan(text: ch, style: style),
        textDirection: TextDirection.ltr,
      )..layout();
      painters.add(tp);
      widths.add(tp.width);
      totalWidth += tp.width + letterGap;
    }
    totalWidth = math.max(1.0, totalWidth - letterGap);
    final totalAngle = totalWidth / arcRadius;
    final scale = totalAngle > math.pi * 1.05
        ? (math.pi * 1.05) / totalAngle
        : 1.0;
    var cursor = 0.0;
    final startAngle = -math.pi / 2 - (totalAngle * scale) / 2;
    for (var i = 0; i < painters.length; i++) {
      final w = widths[i];
      final angle = startAngle + ((cursor + w / 2) / arcRadius) * scale;
      canvas.save();
      canvas.translate(
        center.dx + arcRadius * math.cos(angle),
        center.dy + arcRadius * math.sin(angle),
      );
      canvas.rotate(angle + math.pi / 2);
      painters[i].paint(canvas, Offset(-w / 2, -painters[i].height / 2));
      canvas.restore();
      cursor += w + letterGap;
    }
  }

  @override
  bool shouldRepaint(covariant _ApprovedSealPainter oldDelegate) {
    return oldDelegate.checkProgress != checkProgress ||
        oldDelegate.label != label;
  }
}

/// Canonical burgundy feature surface matching `.card-feat` in CSS/artboards:
/// radial `#C0181F -> #A60405 -> #7E0204` gradient with subtle swoosh curves.
class GtFeatureCard extends StatelessWidget {
  const GtFeatureCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.borderRadius = GtTheme.radiusFeatureCard,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: const RadialGradient(
          center: Alignment.topRight,
          radius: 1.5,
          colors: [
            GtColors.burgundyGradientLight,
            GtColors.burgundy,
            GtColors.burgundyGradientDark,
          ],
          stops: [0.0, 0.4, 1.0],
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _FeatureSwooshPainter())),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

class _FeatureSwooshPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final wave = Path()
      ..moveTo(-10, size.height * 0.82)
      ..cubicTo(
        size.width * 0.22,
        size.height * 0.62,
        size.width * 0.38,
        size.height * 0.98,
        size.width * 0.62,
        size.height * 0.74,
      )
      ..cubicTo(
        size.width * 0.84,
        size.height * 0.52,
        size.width * 0.96,
        size.height * 0.56,
        size.width + 20,
        size.height * 0.62,
      );
    canvas.drawPath(
      wave,
      Paint()
        ..color = GtColors.offWhite.withValues(alpha: 0.14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.drawCircle(
      Offset(size.width * 0.88, size.height * 0.14),
      76,
      Paint()
        ..color = GtColors.offWhite.withValues(alpha: 0.08)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Navy backdrop with dashed orbit circle and cornflower wave (`m_approved.dc.html`).
class GtNavyBackdrop extends StatelessWidget {
  const GtNavyBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _NavyBackdropPainter());
  }
}

class _NavyBackdropPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.45);
    final radius = math.min(size.width, size.height) * 0.44;
    const dashCount = 44;
    final orbitPaint = Paint()
      ..color = GtColors.surfaceWhite.withValues(alpha: 0.1)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    for (var i = 0; i < dashCount; i += 2) {
      final a1 = (i / dashCount) * 2 * math.pi;
      final a2 = ((i + 0.85) / dashCount) * 2 * math.pi;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        a1,
        a2 - a1,
        false,
        orbitPaint,
      );
    }

    final wave = Path()
      ..moveTo(-16, size.height * 0.86)
      ..cubicTo(
        size.width * 0.2,
        size.height * 0.70,
        size.width * 0.36,
        size.height * 0.96,
        size.width * 0.56,
        size.height * 0.82,
      )
      ..cubicTo(
        size.width * 0.78,
        size.height * 0.66,
        size.width * 0.92,
        size.height * 0.68,
        size.width + 20,
        size.height * 0.74,
      );
    canvas.drawPath(
      wave,
      Paint()
        ..color = GtColors.statusCornflower.withValues(alpha: 0.32)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Purposeful vector spot illustrations aligned with the Claude Design visual language.
enum GtEmptyArtKind {
  team,
  milestones,
  tasks,
  calendar,
  focus,
  notifications,
  meetings,
  purchases,
  webCompanion,
}

class GtEmptyIllustration extends StatelessWidget {
  const GtEmptyIllustration({super.key, required this.kind, this.size = 136});

  final GtEmptyArtKind kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * 0.82,
      child: CustomPaint(painter: _GtEmptyArtPainter(kind: kind)),
    );
  }
}

class _GtEmptyArtPainter extends CustomPainter {
  const _GtEmptyArtPainter({required this.kind});

  final GtEmptyArtKind kind;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 220.0;
    final sy = size.height / 180.0;
    final s = math.min(sx, sy);
    canvas.save();
    canvas.translate((size.width - 220 * s) / 2, (size.height - 180 * s) / 2);
    canvas.scale(s, s);

    // Soft blush backdrop shared across spot illustrations
    canvas.drawCircle(
      const Offset(110, 92),
      74,
      Paint()..color = GtColors.softBlush,
    );
    canvas.drawCircle(
      const Offset(110, 92),
      84,
      Paint()
        ..color = GtColors.cardBorder.withValues(alpha: 0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    switch (kind) {
      case GtEmptyArtKind.team:
        _paintTeam(canvas);
      case GtEmptyArtKind.milestones:
        _paintMilestones(canvas);
      case GtEmptyArtKind.tasks:
        _paintTasks(canvas);
      case GtEmptyArtKind.calendar:
        _paintCalendar(canvas);
      case GtEmptyArtKind.focus:
        _paintFocus(canvas);
      case GtEmptyArtKind.notifications:
        _paintNotifications(canvas);
      case GtEmptyArtKind.meetings:
        _paintMeetings(canvas);
      case GtEmptyArtKind.purchases:
        _paintPurchases(canvas);
      case GtEmptyArtKind.webCompanion:
        _paintWebCompanion(canvas);
    }

    canvas.restore();
  }

  void _paintTeam(Canvas canvas) {
    // Connecting arc between student nodes and central GradTrack hub
    final linkPaint = Paint()
      ..color = GtColors.burgundy.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(110, 88), const Offset(56, 62), linkPaint);
    canvas.drawLine(const Offset(110, 88), const Offset(164, 62), linkPaint);
    canvas.drawLine(const Offset(110, 88), const Offset(62, 134), linkPaint);
    canvas.drawLine(const Offset(110, 88), const Offset(158, 134), linkPaint);

    // Central G-mark tile
    final tile = RRect.fromRectAndRadius(
      const Rect.fromLTWH(86, 64, 48, 48),
      const Radius.circular(14),
    );
    canvas.drawRRect(tile, Paint()..color = GtColors.burgundy);
    final gArc = Path()
      ..arcTo(
        Rect.fromCircle(center: const Offset(110, 88), radius: 13),
        -math.pi / 4,
        -7 * math.pi / 4,
        false,
      )
      ..lineTo(114, 88);
    canvas.drawPath(
      gArc,
      Paint()
        ..color = GtColors.offWhite
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(
      const Offset(109.5, 88),
      3.2,
      Paint()..color = GtColors.offWhite,
    );

    // Surrounding member nodes
    _drawMemberNode(canvas, const Offset(56, 62), GtColors.statusNavy, true);
    _drawMemberNode(
      canvas,
      const Offset(164, 62),
      GtColors.surfaceWhite,
      false,
    );
    _drawMemberNode(
      canvas,
      const Offset(62, 134),
      GtColors.surfaceWhite,
      false,
    );
    _drawMemberNode(
      canvas,
      const Offset(158, 134),
      GtColors.statusCobalt,
      true,
    );
  }

  void _drawMemberNode(Canvas canvas, Offset center, Color fill, bool filled) {
    canvas.drawCircle(center, 17, Paint()..color = fill);
    if (!filled) {
      canvas.drawCircle(
        center,
        17,
        Paint()
          ..color = GtColors.outlineInk
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );
      canvas.drawLine(
        center + const Offset(-5, 0),
        center + const Offset(5, 0),
        Paint()
          ..color = GtColors.burgundy
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawLine(
        center + const Offset(0, -5),
        center + const Offset(0, 5),
        Paint()
          ..color = GtColors.burgundy
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
    } else {
      canvas.drawCircle(
        center + const Offset(0, -3.5),
        4.2,
        Paint()..color = GtColors.surfaceWhite,
      );
      final shoulders = Path()
        ..moveTo(center.dx - 7, center.dy + 8)
        ..quadraticBezierTo(
          center.dx,
          center.dy + 1,
          center.dx + 7,
          center.dy + 8,
        );
      canvas.drawPath(
        shoulders,
        Paint()
          ..color = GtColors.surfaceWhite
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  void _paintMilestones(Canvas canvas) {
    final road = Path()
      ..moveTo(40, 142)
      ..cubicTo(74, 142, 74, 102, 110, 100)
      ..cubicTo(146, 98, 142, 62, 180, 54);
    canvas.drawPath(
      road,
      Paint()
        ..color = GtColors.surfaceWhite
        ..style = PaintingStyle.stroke
        ..strokeWidth = 16
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      road,
      Paint()
        ..color = GtColors.burgundy
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      const Offset(40, 142),
      7,
      Paint()..color = GtColors.burgundy,
    );
    _drawMiniFlag(
      canvas,
      const Offset(92, 114),
      GtColors.burgundy,
      filled: true,
    );
    _drawMiniFlag(
      canvas,
      const Offset(138, 86),
      GtColors.surfaceWhite,
      filled: false,
    );
    _drawMiniFlag(
      canvas,
      const Offset(174, 58),
      GtColors.statusNavy,
      filled: true,
    );
  }

  void _drawMiniFlag(
    Canvas canvas,
    Offset base,
    Color fill, {
    required bool filled,
  }) {
    canvas.drawLine(
      base,
      base + const Offset(0, -24),
      Paint()
        ..color = GtColors.ink
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
    final flag = Path()
      ..moveTo(base.dx, base.dy - 24)
      ..lineTo(base.dx + 18, base.dy - 24)
      ..lineTo(base.dx + 13, base.dy - 17.5)
      ..lineTo(base.dx + 18, base.dy - 11)
      ..lineTo(base.dx, base.dy - 11)
      ..close();
    canvas.drawPath(flag, Paint()..color = fill);
    if (!filled) {
      canvas.drawPath(
        flag,
        Paint()
          ..color = GtColors.outlineInk
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  void _paintTasks(Canvas canvas) {
    _drawCard(canvas, const Rect.fromLTWH(48, 38, 124, 52), 14);
    _drawCard(canvas, const Rect.fromLTWH(58, 98, 114, 46), 13);

    final box = RRect.fromRectAndRadius(
      const Rect.fromLTWH(62, 54, 20, 20),
      const Radius.circular(6),
    );
    canvas.drawRRect(box, Paint()..color = GtColors.burgundy);
    final check = Path()
      ..moveTo(67, 64)
      ..lineTo(71, 68)
      ..lineTo(78, 60);
    canvas.drawPath(
      check,
      Paint()
        ..color = GtColors.surfaceWhite
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    _drawBar(canvas, const Rect.fromLTWH(92, 57, 64, 7), GtColors.ink);
    _drawBar(canvas, const Rect.fromLTWH(92, 69, 40, 5), GtColors.cardBorder);

    final box2 = RRect.fromRectAndRadius(
      const Rect.fromLTWH(72, 111, 18, 18),
      const Radius.circular(5.5),
    );
    canvas.drawRRect(
      box2,
      Paint()
        ..color = GtColors.outlineInk
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
    _drawBar(canvas, const Rect.fromLTWH(98, 114, 56, 6), GtColors.ink);
    _drawBar(
      canvas,
      const Rect.fromLTWH(98, 125, 36, 5),
      GtColors.statusBlueBg,
    );
  }

  void _paintCalendar(Canvas canvas) {
    _drawCard(canvas, const Rect.fromLTWH(52, 42, 116, 102), 16);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        const Rect.fromLTWH(52, 42, 116, 26),
        topLeft: const Radius.circular(16),
        topRight: const Radius.circular(16),
      ),
      Paint()..color = GtColors.burgundy,
    );
    for (final x in [82.0, 138.0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x - 3, 35, 6, 14),
          const Radius.circular(3),
        ),
        Paint()..color = GtColors.ink,
      );
    }
    for (var row = 0; row < 2; row++) {
      for (var col = 0; col < 4; col++) {
        final cx = 74.0 + col * 24.0;
        final cy = 90.0 + row * 28.0;
        final isBurgundy = row == 0 && col == 2;
        final isNavy = row == 1 && col == 1;
        canvas.drawCircle(
          Offset(cx, cy),
          6.5,
          Paint()
            ..color = isBurgundy
                ? GtColors.burgundy
                : (isNavy ? GtColors.statusNavy : GtColors.warmSurface),
        );
      }
    }
  }

  void _paintFocus(Canvas canvas) {
    canvas.drawCircle(
      const Offset(110, 96),
      46,
      Paint()..color = GtColors.surfaceWhite,
    );
    canvas.drawCircle(
      const Offset(110, 96),
      46,
      Paint()
        ..color = GtColors.cardBorder
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(110, 96), radius: 34),
      -math.pi / 2,
      4.4,
      false,
      Paint()
        ..color = GtColors.burgundy
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      const Offset(110, 96),
      const Offset(110, 78),
      Paint()
        ..color = GtColors.ink
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      const Offset(110, 96),
      const Offset(124, 102),
      Paint()
        ..color = GtColors.statusNavy
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      const Offset(110, 96),
      4,
      Paint()..color = GtColors.burgundy,
    );
    _drawBar(canvas, const Rect.fromLTWH(98, 40, 24, 6), GtColors.burgundy);
  }

  void _paintNotifications(Canvas canvas) {
    canvas.drawCircle(
      const Offset(110, 92),
      42,
      Paint()..color = GtColors.surfaceWhite,
    );
    final bell = Path()
      ..moveTo(92, 104)
      ..lineTo(128, 104)
      ..lineTo(123, 97)
      ..lineTo(123, 86)
      ..cubicTo(123, 76, 117, 70, 110, 70)
      ..cubicTo(103, 70, 97, 76, 97, 86)
      ..lineTo(97, 97)
      ..close();
    canvas.drawPath(bell, Paint()..color = GtColors.burgundy);
    canvas.drawCircle(
      const Offset(110, 110),
      5,
      Paint()..color = GtColors.burgundy,
    );
    canvas.drawCircle(
      const Offset(132, 70),
      8,
      Paint()..color = GtColors.statusCobalt,
    );
  }

  void _paintMeetings(Canvas canvas) {
    _drawCard(canvas, const Rect.fromLTWH(48, 46, 98, 66), 14);
    _drawBar(canvas, const Rect.fromLTWH(64, 64, 56, 7), GtColors.statusNavy);
    _drawBar(canvas, const Rect.fromLTWH(64, 78, 66, 5), GtColors.cardBorder);
    _drawBar(canvas, const Rect.fromLTWH(64, 90, 44, 5), GtColors.cardBorder);

    _drawCard(canvas, const Rect.fromLTWH(84, 84, 90, 58), 14);
    canvas.drawCircle(
      const Offset(104, 108),
      7,
      Paint()..color = GtColors.burgundy,
    );
    _drawBar(canvas, const Rect.fromLTWH(118, 104, 42, 6), GtColors.ink);
    _drawBar(canvas, const Rect.fromLTWH(98, 123, 60, 5), GtColors.softBlush);
  }

  void _paintPurchases(Canvas canvas) {
    _drawCard(canvas, const Rect.fromLTWH(56, 48, 108, 86), 16);
    final chip = RRect.fromRectAndRadius(
      const Rect.fromLTWH(88, 68, 44, 34),
      const Radius.circular(8),
    );
    canvas.drawRRect(chip, Paint()..color = GtColors.burgundy);
    final pinPaint = Paint()
      ..color = GtColors.outlineInk
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    for (final dx in [-12.0, 0.0, 12.0]) {
      canvas.drawLine(Offset(110 + dx, 62), Offset(110 + dx, 68), pinPaint);
      canvas.drawLine(Offset(110 + dx, 102), Offset(110 + dx, 108), pinPaint);
    }
    _drawBar(
      canvas,
      const Rect.fromLTWH(76, 118, 68, 6),
      GtColors.statusBlueBg,
    );
  }

  void _paintWebCompanion(Canvas canvas) {
    // Desktop browser window
    _drawCard(canvas, const Rect.fromLTWH(40, 44, 122, 84), 14);
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        const Rect.fromLTWH(40, 44, 122, 20),
        topLeft: const Radius.circular(14),
        topRight: const Radius.circular(14),
      ),
      Paint()..color = GtColors.statusNavy,
    );
    _drawBar(canvas, const Rect.fromLTWH(54, 76, 62, 7), GtColors.ink);
    _drawBar(canvas, const Rect.fromLTWH(54, 90, 84, 5), GtColors.cardBorder);
    _drawBar(
      canvas,
      const Rect.fromLTWH(54, 102, 52, 5),
      GtColors.statusBlueBg,
    );

    // Overlapping mobile outline
    _drawCard(canvas, const Rect.fromLTWH(134, 72, 46, 74), 11);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(142, 82, 30, 50),
        const Radius.circular(6),
      ),
      Paint()..color = GtColors.softBlush,
    );
    canvas.drawCircle(
      const Offset(157, 107),
      9,
      Paint()..color = GtColors.burgundy,
    );
  }

  void _drawCard(Canvas canvas, Rect rect, double radius) {
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.drawRRect(rr, Paint()..color = GtColors.surfaceWhite);
    canvas.drawRRect(
      rr,
      Paint()
        ..color = GtColors.cardBorder
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  void _drawBar(Canvas canvas, Rect rect, Color color) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2)),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _GtEmptyArtPainter oldDelegate) =>
      oldDelegate.kind != kind;
}

/// Visual variants for the restrained editorial top-margin line-art motif.
enum GtBackdropVariant { milestones, tasks, calendar, more }

/// Screen-specific CustomPainter vector art with subtle entrance & track
/// animation behind top header regions on light `#F5ECEB` screens.
/// Strictly decorative, non-interactive, and honors reduced-motion settings.
class GtScreenTrackBackdrop extends StatefulWidget {
  const GtScreenTrackBackdrop({
    super.key,
    required this.variant,
    this.height = 132,
  });

  final GtBackdropVariant variant;
  final double height;

  @override
  State<GtScreenTrackBackdrop> createState() => _GtScreenTrackBackdropState();
}

class _GtScreenTrackBackdropState extends State<GtScreenTrackBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (GtMotion.reduceMotion(context)) {
      _controller.stop();
      _controller.value = 1.0;
    } else if (_controller.value == 0.0 && !_controller.isAnimating) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = GtMotion.reduceMotion(context);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final progress = reduce ? 1.0 : _controller.value;
              return CustomPaint(
                painter: _ScreenTrackBackdropPainter(
                  variant: widget.variant,
                  progress: progress,
                  reduceMotion: reduce,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _ScreenTrackBackdropPainter extends CustomPainter {
  const _ScreenTrackBackdropPainter({
    required this.variant,
    required this.progress,
    required this.reduceMotion,
  });

  final GtBackdropVariant variant;
  final double progress;
  final bool reduceMotion;

  double _pop(double start, {double span = 0.24}) {
    if (reduceMotion) return 1.0;
    final t = ((progress - start) / span).clamp(0.0, 1.0);
    if (t <= 0) return 0.0;
    return GtMotion.settle.transform(t).clamp(0.0, 1.14);
  }

  double _ease(double start, {double span = 0.36}) {
    if (reduceMotion) return 1.0;
    final t = ((progress - start) / span).clamp(0.0, 1.0);
    return GtMotion.standard.transform(t).clamp(0.0, 1.0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final drawT = reduceMotion
        ? 1.0
        : GtMotion.draw.transform((progress / 0.58).clamp(0.0, 1.0));
    final travelT = reduceMotion
        ? 1.0
        : GtMotion.draw.transform(((progress - 0.42) / 0.45).clamp(0.0, 1.0));
    final beaconT = reduceMotion
        ? 1.0
        : ((progress - 0.62) / 0.36).clamp(0.0, 1.0);

    // Shared brand architectural G-ring arcs & soft blush wash in top-right margin.
    final ringCenter = Offset(size.width * 0.91, size.height * 0.30);
    final outerRadius = math.min(size.width * 0.21, 82.0);
    final innerRadius = outerRadius * 0.68;

    canvas.drawCircle(
      ringCenter,
      outerRadius * 0.90,
      Paint()
        ..color = GtColors.softBlush.withValues(
          alpha: 0.56 * drawT.clamp(0, 1),
        ),
    );

    canvas.drawArc(
      Rect.fromCircle(center: ringCenter, radius: outerRadius),
      math.pi * 0.48,
      math.pi * 1.15 * drawT,
      false,
      Paint()
        ..color = GtColors.burgundy.withValues(alpha: 0.10)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );

    // Dashed inner orbit arc echoing the GradTrack G-ring motif.
    const dashCount = 16;
    for (var i = 0; i < dashCount; i += 2) {
      final frac = i / dashCount;
      if (frac > drawT) break;
      final a1 = math.pi * 0.56 + frac * math.pi * 1.02;
      final a2 = a1 + (math.pi * 1.02 / dashCount) * 0.62;
      canvas.drawArc(
        Rect.fromCircle(center: ringCenter, radius: innerRadius),
        a1,
        a2 - a1,
        false,
        Paint()
          ..color = GtColors.mutedBorder.withValues(alpha: 0.42)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..strokeCap = StrokeCap.round,
      );
    }

    switch (variant) {
      case GtBackdropVariant.milestones:
        _paintMilestonesScene(canvas, size, drawT, travelT, beaconT);
      case GtBackdropVariant.tasks:
        _paintTasksScene(canvas, size, drawT, travelT, beaconT);
      case GtBackdropVariant.calendar:
        _paintCalendarScene(canvas, size, drawT, travelT, beaconT);
      case GtBackdropVariant.more:
        _paintMoreScene(canvas, size, drawT, beaconT);
    }
  }

  void _paintMilestonesScene(
    Canvas canvas,
    Size size,
    double drawT,
    double travelT,
    double beaconT,
  ) {
    final w = size.width;
    final h = size.height;

    // Keep the winding milestone path strictly in the upper-right header shelf
    // (x >= 0.68w, y in [0.46h..0.78h]), well clear of the title, context line,
    // search button, and the burgundy hero card below.
    final road = Path()
      ..moveTo(w * 0.67, h * 0.78)
      ..cubicTo(w * 0.74, h * 0.76, w * 0.77, h * 0.56, w * 0.85, h * 0.56)
      ..cubicTo(w * 0.91, h * 0.56, w * 0.95, h * 0.68, w + 8, h * 0.60);

    final metric = road.computeMetrics().first;
    final drawnRoad = metric.extractPath(0, metric.length * drawT);

    canvas.drawPath(
      drawnRoad,
      Paint()
        ..color = GtColors.surfaceWhite.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      drawnRoad,
      Paint()
        ..color = GtColors.cardBorder.withValues(alpha: 0.58)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.5
        ..strokeCap = StrokeCap.round,
    );

    final activeRatio = 0.64 * drawT;
    canvas.drawPath(
      metric.extractPath(0, metric.length * activeRatio),
      Paint()
        ..color = GtColors.burgundy.withValues(alpha: 0.34)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );

    // Subtle traveling progress bead along the active segment.
    if (!reduceMotion && travelT > 0.02 && travelT < 0.98) {
      final beadTangent = metric.getTangentForOffset(
        metric.length * (0.64 * travelT),
      );
      if (beadTangent != null) {
        final fade = math.sin(travelT * math.pi).clamp(0.0, 1.0);
        canvas.drawCircle(
          beadTangent.position,
          3.2,
          Paint()..color = GtColors.burgundy.withValues(alpha: 0.40 * fade),
        );
      }
    }

    // Stage 1 completed node.
    final p1 = metric.getTangentForOffset(metric.length * 0.14)?.position;
    final s1 = _pop(0.22);
    if (p1 != null && s1 > 0) {
      canvas.drawCircle(
        p1,
        4.4 * s1,
        Paint()..color = GtColors.burgundy.withValues(alpha: 0.55),
      );
      canvas.drawCircle(p1, 1.8 * s1, Paint()..color = GtColors.surfaceWhite);
    }

    // Stage 2 active milestone pennant flag + restrained beacon ripple.
    final p2 = metric.getTangentForOffset(metric.length * 0.50)?.position;
    final s2 = _pop(0.38);
    if (p2 != null && s2 > 0) {
      if (!reduceMotion && beaconT > 0 && beaconT < 1) {
        canvas.drawCircle(
          p2,
          5.0 + 10.0 * beaconT,
          Paint()
            ..color = GtColors.burgundy.withValues(alpha: (1 - beaconT) * 0.26)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
      }
      _drawTrackFlag(
        canvas,
        p2,
        scale: s2 * 0.72,
        fill: GtColors.burgundy.withValues(alpha: 0.65),
        poleColor: GtColors.ink.withValues(alpha: 0.45),
      );
    }

    // Stage 3 upcoming goal node.
    final p3 = metric.getTangentForOffset(metric.length * 0.84)?.position;
    final s3 = _pop(0.54);
    if (p3 != null && s3 > 0) {
      canvas.drawCircle(
        p3,
        4.2 * s3,
        Paint()..color = GtColors.surfaceWhite.withValues(alpha: 0.92),
      );
      canvas.drawCircle(
        p3,
        4.2 * s3,
        Paint()
          ..color = GtColors.statusNavy.withValues(alpha: 0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  void _drawTrackFlag(
    Canvas canvas,
    Offset base, {
    required double scale,
    required Color fill,
    required Color poleColor,
    Color? border,
  }) {
    canvas.save();
    canvas.translate(base.dx, base.dy);
    canvas.scale(scale, scale);
    canvas.drawCircle(Offset.zero, 4.2, Paint()..color = GtColors.surfaceWhite);
    canvas.drawCircle(
      Offset.zero,
      4.2,
      Paint()
        ..color = poleColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
    canvas.drawLine(
      const Offset(0, -3),
      const Offset(0, -25),
      Paint()
        ..color = poleColor
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );
    final flag = Path()
      ..moveTo(0, -25)
      ..lineTo(18, -25)
      ..lineTo(13, -19)
      ..lineTo(18, -13)
      ..lineTo(0, -13)
      ..close();
    canvas.drawPath(flag, Paint()..color = fill);
    if (border != null) {
      canvas.drawPath(
        flag,
        Paint()
          ..color = border
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
    }
    canvas.restore();
  }

  void _paintTasksScene(
    Canvas canvas,
    Size size,
    double drawT,
    double travelT,
    double beaconT,
  ) {
    final w = size.width;
    final h = size.height;

    // Keep the vector check-track strictly in the open center gap between
    // "Tasks" on the left and the Search / "+ New task" controls on the right.
    final startX = math.max(106.0, w * 0.285);
    final endX = math.min(w - 196.0, w * 0.465);
    if (endX - startX < 36) return;

    final midX = (startX + endX) * 0.5;
    final baseY = h * 0.48;
    final arc = Path()
      ..moveTo(startX, baseY + 5)
      ..cubicTo(
        startX + (midX - startX) * 0.65,
        baseY - 12,
        midX + (endX - midX) * 0.35,
        baseY + 10,
        endX,
        baseY - 4,
      );

    final arcMetric = arc.computeMetrics().first;
    canvas.drawPath(
      arcMetric.extractPath(0, arcMetric.length * drawT),
      Paint()
        ..color = GtColors.burgundy.withValues(alpha: 0.28)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );

    if (!reduceMotion && travelT > 0.04 && travelT < 0.96) {
      final bead = arcMetric.getTangentForOffset(arcMetric.length * travelT);
      if (bead != null) {
        final fade = math.sin(travelT * math.pi).clamp(0.0, 1.0);
        canvas.drawCircle(
          bead.position,
          3.0,
          Paint()..color = GtColors.burgundy.withValues(alpha: 0.45 * fade),
        );
      }
    }

    // Node 1: open task dot
    final n1 = arcMetric.getTangentForOffset(0)?.position;
    final p1 = _pop(0.18);
    if (n1 != null && p1 > 0) {
      canvas.drawCircle(
        n1,
        3.6 * p1,
        Paint()..color = GtColors.surfaceWhite.withValues(alpha: 0.95),
      );
      canvas.drawCircle(
        n1,
        3.6 * p1,
        Paint()
          ..color = GtColors.outlineInk.withValues(alpha: 0.65)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    // Node 2: in-progress cobalt dot
    final n2 = arcMetric.getTangentForOffset(arcMetric.length * 0.5)?.position;
    final p2 = _pop(0.32);
    if (n2 != null && p2 > 0) {
      canvas.drawCircle(
        n2,
        4.0 * p2,
        Paint()..color = GtColors.statusCobalt.withValues(alpha: 0.72),
      );
    }

    // Node 3: completed check seal + restrained beacon ripple
    final endNode = arcMetric.getTangentForOffset(arcMetric.length)?.position;
    final sealPop = _pop(0.46);
    if (endNode != null && sealPop > 0) {
      if (!reduceMotion && beaconT > 0 && beaconT < 1) {
        canvas.drawCircle(
          endNode,
          8.5 + 9.0 * beaconT,
          Paint()
            ..color = GtColors.burgundy.withValues(alpha: (1 - beaconT) * 0.24)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
      }
      canvas.drawCircle(
        endNode,
        9.0 * sealPop,
        Paint()..color = GtColors.burgundy.withValues(alpha: 0.75),
      );
      final p = Path()
        ..moveTo(endNode.dx - 3.6, endNode.dy + 0.3)
        ..lineTo(endNode.dx - 1.0, endNode.dy + 2.8)
        ..lineTo(endNode.dx + 4.0, endNode.dy - 2.8);
      canvas.drawPath(
        p,
        Paint()
          ..color = GtColors.surfaceWhite
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  void _paintCalendarScene(
    Canvas canvas,
    Size size,
    double drawT,
    double travelT,
    double beaconT,
  ) {
    final w = size.width;
    final h = size.height;

    // Schedule timeline arc sweeping through upper-right margin behind the calendar sheet.
    final arc = Path()
      ..moveTo(w * 0.44, h * 0.56)
      ..cubicTo(w * 0.56, h * 0.72, w * 0.68, h * 0.24, w * 0.90, h * 0.34);
    final arcMetric = arc.computeMetrics().first;
    canvas.drawPath(
      arcMetric.extractPath(0, arcMetric.length * drawT),
      Paint()
        ..color = GtColors.burgundy.withValues(alpha: 0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round,
    );

    if (!reduceMotion && travelT > 0.04 && travelT < 0.96) {
      final bead = arcMetric.getTangentForOffset(arcMetric.length * travelT);
      if (bead != null) {
        final fade = math.sin(travelT * math.pi).clamp(0.0, 1.0);
        canvas.drawCircle(
          bead.position,
          3.1,
          Paint()..color = GtColors.burgundy.withValues(alpha: 0.42 * fade),
        );
      }
    }

    // Compact stylized calendar page in the open upper-right quadrant.
    final sheetT = _ease(0.08);
    if (sheetT > 0) {
      final dy = 8.0 * (1 - sheetT);
      final sheetRect = Rect.fromLTWH(w - 90, 11 + dy, 70, 54);
      final sheetRRect = RRect.fromRectAndRadius(
        sheetRect,
        const Radius.circular(11),
      );
      canvas.save();
      canvas.translate(sheetRect.center.dx, sheetRect.center.dy);
      canvas.rotate(-0.045);
      canvas.translate(-sheetRect.center.dx, -sheetRect.center.dy);

      canvas.drawRRect(
        sheetRRect,
        Paint()..color = GtColors.surfaceWhite.withValues(alpha: 0.92 * sheetT),
      );
      canvas.drawRRect(
        sheetRRect,
        Paint()
          ..color = GtColors.cardBorder.withValues(alpha: 0.95 * sheetT)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );

      // Burgundy calendar top header bar.
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(sheetRect.left, sheetRect.top, sheetRect.width, 15),
          topLeft: const Radius.circular(11),
          topRight: const Radius.circular(11),
        ),
        Paint()..color = GtColors.burgundy.withValues(alpha: 0.65 * sheetT),
      );

      // Calendar binding rings.
      for (final dx in [19.0, 51.0]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              sheetRect.left + dx - 2.2,
              sheetRect.top - 3.5,
              4.4,
              8,
            ),
            const Radius.circular(2.2),
          ),
          Paint()..color = GtColors.ink.withValues(alpha: 0.45 * sheetT),
        );
      }

      // 4x2 date dots grid inside calendar sheet.
      for (var row = 0; row < 2; row++) {
        for (var col = 0; col < 4; col++) {
          final cx = sheetRect.left + 14 + col * 14.0;
          final cy = sheetRect.top + 26 + row * 14.0;
          final idx = row * 4 + col;
          final dotPop = _pop(0.24 + idx * 0.035);
          if (dotPop <= 0) continue;

          final isMilestoneDay = row == 0 && col == 2;
          final isTaskDay = row == 1 && col == 1;
          final isReminderDay = row == 1 && col == 3;

          if (isMilestoneDay) {
            if (!reduceMotion && beaconT > 0 && beaconT < 1) {
              canvas.drawCircle(
                Offset(cx, cy),
                4.5 + 7.0 * beaconT,
                Paint()
                  ..color = GtColors.burgundy.withValues(
                    alpha: (1 - beaconT) * 0.34,
                  )
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 1.3,
              );
            }
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromCenter(
                  center: Offset(cx, cy),
                  width: 7.5 * dotPop,
                  height: 7.5 * dotPop,
                ),
                const Radius.circular(2.2),
              ),
              Paint()..color = GtColors.burgundy.withValues(alpha: 0.74),
            );
          } else if (isTaskDay) {
            canvas.drawCircle(
              Offset(cx, cy),
              3.5 * dotPop,
              Paint()..color = GtColors.statusNavy.withValues(alpha: 0.65),
            );
          } else if (isReminderDay) {
            canvas.drawCircle(
              Offset(cx, cy),
              3.3 * dotPop,
              Paint()
                ..color = GtColors.accentCrimson.withValues(alpha: 0.68)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.4,
            );
          } else {
            canvas.drawCircle(
              Offset(cx, cy),
              3.0 * dotPop,
              Paint()..color = GtColors.warmSurface,
            );
          }
        }
      }
      canvas.restore();
    }

    // Small scheduled node on the left end of the timeline arc.
    final startPos = arcMetric
        .getTangentForOffset(arcMetric.length * 0.16)
        ?.position;
    final startPop = _pop(0.32);
    if (startPos != null && startPop > 0) {
      canvas.drawCircle(
        startPos,
        3.8 * startPop,
        Paint()..color = GtColors.statusNavy.withValues(alpha: 0.48),
      );
    }
  }

  void _paintMoreScene(Canvas canvas, Size size, double drawT, double beaconT) {
    final w = size.width;
    final h = size.height;
    final hubCenter = Offset(w * 0.87, h * 0.44);
    final satellites = <Offset>[
      Offset(w * 0.72, h * 0.34),
      Offset(w * 0.77, h * 0.72),
      Offset(w * 0.94, h * 0.74),
    ];

    final linkPaint = Paint()
      ..color = GtColors.burgundy.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;

    for (final node in satellites) {
      final path = Path()
        ..moveTo(hubCenter.dx, hubCenter.dy)
        ..lineTo(node.dx, node.dy);
      final metric = path.computeMetrics().first;
      canvas.drawPath(metric.extractPath(0, metric.length * drawT), linkPaint);
    }

    for (var i = 0; i < satellites.length; i++) {
      final pop = _pop(0.24 + i * 0.1);
      if (pop <= 0) continue;
      canvas.drawCircle(
        satellites[i],
        3.6 * pop,
        Paint()..color = GtColors.surfaceWhite.withValues(alpha: 0.95),
      );
      canvas.drawCircle(
        satellites[i],
        3.6 * pop,
        Paint()
          ..color = (i == 1 ? GtColors.statusNavy : GtColors.burgundy)
              .withValues(alpha: 0.62)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    final hubPop = _pop(0.18);
    if (hubPop > 0) {
      if (!reduceMotion && beaconT > 0 && beaconT < 1) {
        canvas.drawCircle(
          hubCenter,
          6.5 + 8.0 * beaconT,
          Paint()
            ..color = GtColors.burgundy.withValues(alpha: (1 - beaconT) * 0.24)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
      }
      canvas.drawCircle(
        hubCenter,
        5.5 * hubPop,
        Paint()..color = GtColors.burgundy.withValues(alpha: 0.72),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ScreenTrackBackdropPainter oldDelegate) {
    return oldDelegate.variant != variant ||
        oldDelegate.progress != progress ||
        oldDelegate.reduceMotion != reduceMotion;
  }
}

/// Visual variants for the restrained full-canvas GradTrack vector backdrop.
enum GtCanvasVariant {
  home,
  project,
  tasks,
  calendar,
  more,
  auth,
  detail,
  focus,
  meetings,
  inventory,
  reminders,
  team,
  profile,
}

/// Subtle, product-specific full-viewport vector background art built from the
/// GradTrack G-ring and winding project-track motif on `#F5ECEB`.
/// Strictly decorative and non-interactive so foreground cards and text remain crisp.
class GtCanvasBackdrop extends StatelessWidget {
  const GtCanvasBackdrop({super.key, required this.variant});

  final GtCanvasVariant variant;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _GtCanvasBackdropPainter(variant: variant),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

class _GtCanvasBackdropPainter extends CustomPainter {
  const _GtCanvasBackdropPainter({required this.variant});

  final GtCanvasVariant variant;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final w = size.width;
    final h = size.height;

    // 1. Soft top-right ambient blush glow & concentric G-ring arcs.
    final topCenter = Offset(w * 0.92, h * 0.10);
    final topRadius = math.min(w * 0.36, 154.0);
    canvas.drawCircle(
      topCenter,
      topRadius,
      Paint()..color = GtColors.softBlush.withValues(alpha: 0.45),
    );
    canvas.drawArc(
      Rect.fromCircle(center: topCenter, radius: topRadius * 0.86),
      math.pi * 0.48,
      math.pi * 1.12,
      false,
      Paint()
        ..color = GtColors.burgundy.withValues(alpha: 0.065)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );

    // 2. Bottom-left ambient soft blush circle + large watermark G-ring arc.
    final bottomCenter = Offset(w * 0.14, h * 0.88);
    final bottomRadius = math.min(w * 0.42, 180.0);
    canvas.drawCircle(
      bottomCenter,
      bottomRadius * 0.78,
      Paint()..color = GtColors.softBlush.withValues(alpha: 0.36),
    );
    canvas.drawArc(
      Rect.fromCircle(
        center: Offset(w * 0.84, h * 0.86),
        radius: bottomRadius * 0.82,
      ),
      -math.pi * 0.25,
      -math.pi * 1.45,
      false,
      Paint()
        ..color = GtColors.burgundy.withValues(alpha: 0.055)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      Offset(w * 0.84 + bottomRadius * 0.82, h * 0.86),
      Offset(w * 0.84 + bottomRadius * 0.46, h * 0.86),
      Paint()
        ..color = GtColors.burgundy.withValues(alpha: 0.055)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );

    // 3. Lower-viewport winding project track anchoring sparse screens cleanly.
    final trackY = switch (variant) {
      GtCanvasVariant.tasks => h * 0.67,
      GtCanvasVariant.project => h * 0.72,
      GtCanvasVariant.calendar => h * 0.80,
      GtCanvasVariant.focus => h * 0.78,
      _ => h * 0.84,
    };

    final track = Path()
      ..moveTo(-16, trackY + 26)
      ..cubicTo(
        w * 0.20,
        trackY - 36,
        w * 0.44,
        trackY + 46,
        w * 0.68,
        trackY - 12,
      )
      ..cubicTo(
        w * 0.84,
        trackY - 48,
        w * 0.94,
        trackY - 24,
        w + 18,
        trackY - 34,
      );

    canvas.drawPath(
      track,
      Paint()
        ..color = GtColors.burgundy.withValues(alpha: 0.085)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round,
    );

    final shadowTrack = Path()
      ..moveTo(-16, trackY + 40)
      ..cubicTo(
        w * 0.22,
        trackY - 22,
        w * 0.46,
        trackY + 58,
        w * 0.70,
        trackY + 2,
      )
      ..cubicTo(
        w * 0.85,
        trackY - 34,
        w * 0.95,
        trackY - 10,
        w + 18,
        trackY - 20,
      );
    canvas.drawPath(
      shadowTrack,
      Paint()
        ..color = GtColors.mutedBorder.withValues(alpha: 0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..strokeCap = StrokeCap.round,
    );

    final metric = track.computeMetrics().first;
    const nodeFractions = <double>[0.18, 0.46, 0.74];
    for (var i = 0; i < nodeFractions.length; i++) {
      final pos = metric
          .getTangentForOffset(metric.length * nodeFractions[i])
          ?.position;
      if (pos == null) continue;
      final isFocusNode = i == 1;
      final nodeColor = i == 2 ? GtColors.statusNavy : GtColors.burgundy;
      canvas.drawCircle(
        pos,
        isFocusNode ? 5.5 : 4.2,
        Paint()..color = GtColors.surfaceWhite.withValues(alpha: 0.85),
      );
      canvas.drawCircle(
        pos,
        isFocusNode ? 5.5 : 4.2,
        Paint()
          ..color = nodeColor.withValues(alpha: isFocusNode ? 0.22 : 0.16)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
      if (isFocusNode) {
        canvas.drawCircle(
          pos,
          2.2,
          Paint()..color = GtColors.burgundy.withValues(alpha: 0.24),
        );
      }
    }

    // 4. Variant-specific subtle architectural cues.
    if (variant == GtCanvasVariant.focus) {
      final ringCenter = Offset(w * 0.5, h * 0.80);
      for (final r in [52.0, 76.0]) {
        canvas.drawCircle(
          ringCenter,
          r,
          Paint()
            ..color = GtColors.burgundy.withValues(alpha: 0.045)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      }
    } else if (variant == GtCanvasVariant.calendar) {
      // Subtle horizon tick marks along the lower track
      for (var i = 0; i < 6; i++) {
        final x = w * (0.14 + i * 0.14);
        canvas.drawLine(
          Offset(x, h * 0.90),
          Offset(x, h * 0.90 + (i.isEven ? 8 : 5)),
          Paint()
            ..color = GtColors.mutedBorder.withValues(alpha: 0.30)
            ..strokeWidth = 1.3
            ..strokeCap = StrokeCap.round,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GtCanvasBackdropPainter oldDelegate) {
    return oldDelegate.variant != variant;
  }
}
