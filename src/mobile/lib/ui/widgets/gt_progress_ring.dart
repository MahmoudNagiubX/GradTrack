import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/motion/gt_motion.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';

/// Animated circular progress ring with tabular counter matching `m_home.dc.html`
/// and `m_tasks.dc.html`.
class GtProgressRing extends StatefulWidget {
  const GtProgressRing({
    super.key,
    required this.progress,
    required this.centerLabel,
    this.subLabel,
    this.size = 96,
    this.strokeWidth = 9,
    this.progressColor = GtColors.offWhite,
    this.trackColor,
    this.labelColor = GtColors.surfaceWhite,
    this.subLabelColor = GtColors.roseText,
    this.labelFontSize = 26,
    this.countTarget,
  });

  final double progress;
  final String centerLabel;
  final String? subLabel;
  final double size;
  final double strokeWidth;
  final Color progressColor;
  final Color? trackColor;
  final Color labelColor;
  final Color subLabelColor;
  final double labelFontSize;
  final int? countTarget;

  @override
  State<GtProgressRing> createState() => _GtProgressRingState();
}

class _GtProgressRingState extends State<GtProgressRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  double _from = 0;
  double _to = 0;

  @override
  void initState() {
    super.initState();
    _to = widget.progress.clamp(0.0, 1.0);
    _controller = AnimationController(
      vsync: this,
      duration: GtMotion.ringDuration,
    )..forward();
  }

  @override
  void didUpdateWidget(covariant GtProgressRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.progress.clamp(0.0, 1.0);
    if ((oldWidget.progress - widget.progress).abs() > 0.001) {
      _from = _lerpValue();
      _to = next;
      _controller
        ..duration = const Duration(milliseconds: 700)
        ..forward(from: 0);
    }
  }

  double _lerpValue() {
    final curved = GtMotion.draw.transform(_controller.value);
    return _from + (_to - _from) * curved;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = GtMotion.reduceMotion(context);
    final target = widget.progress.clamp(0.0, 1.0);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final current = reduce ? target : _lerpValue();
        final displayText = widget.countTarget != null && !reduce
            ? '${(widget.countTarget! * (current / (target == 0 ? 1 : target))).round().clamp(0, widget.countTarget!)}%'
            : widget.centerLabel;

        return SizedBox(
          width: widget.size,
          height: widget.size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: Size.square(widget.size),
                painter: _ProgressRingPainter(
                  progress: current,
                  strokeWidth: widget.strokeWidth,
                  progressColor: widget.progressColor,
                  trackColor:
                      widget.trackColor ??
                      widget.progressColor.withValues(alpha: 0.2),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    displayText,
                    style: GtTheme.display(
                      size: widget.labelFontSize,
                      weight: FontWeight.w800,
                      color: widget.labelColor,
                      letterSpacing: -0.03,
                      tabular: true,
                    ),
                  ),
                  if (widget.subLabel != null) ...[
                    const SizedBox(height: 1),
                    Text(
                      widget.subLabel!,
                      style: GtTheme.body(
                        size: widget.size >= 80 ? 11 : 10.5,
                        weight: FontWeight.w600,
                        color: widget.subLabelColor,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ProgressRingPainter extends CustomPainter {
  const _ProgressRingPainter({
    required this.progress,
    required this.strokeWidth,
    required this.progressColor,
    required this.trackColor,
  });

  final double progress;
  final double strokeWidth;
  final Color progressColor;
  final Color trackColor;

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

    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress.clamp(0.0, 1.0),
        false,
        Paint()
          ..color = progressColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ProgressRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.progressColor != progressColor ||
        oldDelegate.trackColor != trackColor;
  }
}
