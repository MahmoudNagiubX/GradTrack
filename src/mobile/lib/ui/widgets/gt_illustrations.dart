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

    // Arc text along top
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: GtTheme.body(
          size: 11.5,
          weight: FontWeight.w800,
          color: GtColors.statusNavy,
          letterSpacing: 2.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(100 - tp.width / 2, 46));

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
