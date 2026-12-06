import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/motion/gt_motion.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';

/// CustomPainter for the GradTrack "G as a project track" mark.
///
/// Exact geometry from `Main.dc.html`:
/// - 64x64 coordinate space, rounded tile rx=18
/// - Open ring centered at (32, 32), r=18, starting at -45 deg (44.7, 19.3)
///   sweeping counter-clockwise 315 deg to (50, 32), then inward bar to (38, 32)
/// - Center node at (31, 32), r=4.5 (dropped below 24 px)
class GtLogoMarkPainter extends CustomPainter {
  const GtLogoMarkPainter({
    required this.tileColor,
    required this.strokeColor,
    this.drawProgress = 1.0,
    this.nodeScale = 1.0,
    this.pulseProgress = 0.0,
    this.showNode = true,
    this.strokeWidthScale = 1.0,
  });

  final Color tileColor;
  final Color strokeColor;
  final double drawProgress;
  final double nodeScale;
  final double pulseProgress;
  final bool showNode;
  final double strokeWidthScale;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 64.0;
    final sy = size.height / 64.0;
    final s = math.min(sx, sy);

    canvas.save();
    canvas.translate((size.width - 64.0 * s) / 2, (size.height - 64.0 * s) / 2);
    canvas.scale(s, s);

    // Tile
    final tileRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, 64, 64),
      const Radius.circular(18),
    );
    canvas.drawRRect(tileRect, Paint()..color = tileColor);

    // Track path: 315 deg counter-clockwise arc + horizontal bar to x=38
    if (drawProgress > 0) {
      final path = Path()
        ..arcTo(
          Rect.fromCircle(center: const Offset(32, 32), radius: 18),
          -math.pi / 4,
          -7 * math.pi / 4,
          false,
        )
        ..lineTo(38, 32);

      final metric = path.computeMetrics().first;
      final clamped = drawProgress.clamp(0.0, 1.0);
      final extracted = metric.extractPath(0, metric.length * clamped);

      final trackPaint = Paint()
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.0 * strokeWidthScale
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      canvas.drawPath(extracted, trackPaint);
    }

    // Pulse ring behind node
    if (showNode && pulseProgress > 0 && pulseProgress < 1) {
      final pulseRadius = 4.5 * (1.0 + 1.6 * pulseProgress);
      final pulseOpacity = (1.0 - pulseProgress) * 0.6;
      canvas.drawCircle(
        const Offset(31, 32),
        pulseRadius,
        Paint()..color = GtColors.accentCrimson.withValues(alpha: pulseOpacity),
      );
    }

    // Center destination node
    if (showNode && nodeScale > 0) {
      canvas.drawCircle(
        const Offset(31, 32),
        4.5 * nodeScale,
        Paint()..color = strokeColor,
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant GtLogoMarkPainter oldDelegate) {
    return oldDelegate.tileColor != tileColor ||
        oldDelegate.strokeColor != strokeColor ||
        oldDelegate.drawProgress != drawProgress ||
        oldDelegate.nodeScale != nodeScale ||
        oldDelegate.pulseProgress != pulseProgress ||
        oldDelegate.showNode != showNode ||
        oldDelegate.strokeWidthScale != strokeWidthScale;
  }
}

class GtLogoMark extends StatelessWidget {
  const GtLogoMark({
    super.key,
    this.size = 44,
    this.inverted = false,
    this.drawProgress = 1.0,
    this.nodeScale = 1.0,
    this.pulseProgress = 0.0,
  });

  final double size;
  final bool inverted;
  final double drawProgress;
  final double nodeScale;
  final double pulseProgress;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: GtLogoMarkPainter(
          tileColor: inverted ? GtColors.offWhite : GtColors.burgundy,
          strokeColor: inverted ? GtColors.burgundy : GtColors.offWhite,
          drawProgress: drawProgress,
          nodeScale: nodeScale,
          pulseProgress: pulseProgress,
          showNode: size >= 24,
          strokeWidthScale: size < 36 ? 1.2 : 1.0,
        ),
      ),
    );
  }
}

class GtWordmark extends StatelessWidget {
  const GtWordmark({
    super.key,
    this.markSize = 28,
    this.fontSize = 18,
    this.onDark = false,
  });

  final double markSize;
  final double fontSize;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GtLogoMark(size: markSize, inverted: onDark),
        const SizedBox(width: 8),
        RichText(
          text: TextSpan(
            style: GtTheme.display(
              size: fontSize,
              weight: FontWeight.w800,
              letterSpacing: -0.035,
              color: onDark ? GtColors.surfaceWhite : GtColors.ink,
            ),
            children: [
              const TextSpan(text: 'Grad'),
              TextSpan(
                text: 'Track',
                style: TextStyle(
                  color: onDark ? GtColors.roseText : GtColors.burgundy,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Rotating G-ring spinner matching `motion_spec.dc.html` & `m_splash.dc.html`.
class GtRingSpinner extends StatefulWidget {
  const GtRingSpinner({
    super.key,
    this.size = 20,
    this.color = GtColors.offWhite,
    this.trackColor,
    this.strokeWidth = 2.5,
  });

  final double size;
  final Color color;
  final Color? trackColor;
  final double strokeWidth;

  @override
  State<GtRingSpinner> createState() => _GtRingSpinnerState();
}

class _GtRingSpinnerState extends State<GtRingSpinner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1050),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (GtMotion.reduceMotion(context)) {
      if (_controller.isAnimating) {
        _controller.stop();
      }
      _controller.value = 0.0;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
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
    if (reduce) {
      return SizedBox(
        width: widget.size,
        height: widget.size,
        child: CustomPaint(
          painter: _SpinnerPainter(
            angle: 0,
            color: widget.color,
            trackColor:
                widget.trackColor ?? widget.color.withValues(alpha: 0.25),
            strokeWidth: widget.strokeWidth,
          ),
        ),
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return SizedBox(
          width: widget.size,
          height: widget.size,
          child: CustomPaint(
            painter: _SpinnerPainter(
              angle: _controller.value * 2 * math.pi,
              color: widget.color,
              trackColor:
                  widget.trackColor ?? widget.color.withValues(alpha: 0.25),
              strokeWidth: widget.strokeWidth,
            ),
          ),
        );
      },
    );
  }
}

class _SpinnerPainter extends CustomPainter {
  const _SpinnerPainter({
    required this.angle,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
  });

  final double angle;
  final Color color;
  final Color trackColor;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      angle - math.pi / 2,
      math.pi * 0.75,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _SpinnerPainter oldDelegate) {
    return oldDelegate.angle != angle || oldDelegate.color != color;
  }
}
