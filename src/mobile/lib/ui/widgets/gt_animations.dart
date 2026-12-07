import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/motion/gt_motion.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import 'gt_logo.dart';

/// Staggered entrance rise animation using `GtMotion.standard`.
class GtRiseIn extends StatefulWidget {
  const GtRiseIn({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.offsetY = 14,
  });

  final Widget child;
  final Duration delay;
  final double offsetY;

  @override
  State<GtRiseIn> createState() => _GtRiseInState();
}

class _GtRiseInState extends State<GtRiseIn>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _delayTimer;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: GtMotion.riseDuration,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (GtMotion.reduceMotion(context)) {
      _delayTimer?.cancel();
      _delayTimer = null;
      _started = true;
      _controller.value = 1.0;
      return;
    }
    if (!_started) {
      _started = true;
      if (widget.delay == Duration.zero) {
        _controller.forward();
      } else {
        _delayTimer = Timer(widget.delay, () {
          if (mounted && !GtMotion.reduceMotion(context)) {
            _controller.forward();
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (GtMotion.reduceMotion(context)) {
      return widget.child;
    }

    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = GtMotion.standard.transform(_controller.value);
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, widget.offsetY * (1.0 - t)),
            child: child,
          ),
        );
      },
    );
  }
}

/// 2x horizontal shake (+-5px, 350ms) for validation feedback (`motion_spec.dc.html`).
class GtShakeError extends StatefulWidget {
  const GtShakeError({
    super.key,
    required this.shakeTrigger,
    required this.child,
  });

  final int shakeTrigger;
  final Widget child;

  @override
  State<GtShakeError> createState() => _GtShakeErrorState();
}

class _GtShakeErrorState extends State<GtShakeError>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: GtMotion.shakeDuration,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (GtMotion.reduceMotion(context) && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0.0;
    }
  }

  @override
  void didUpdateWidget(covariant GtShakeError oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.shakeTrigger != oldWidget.shakeTrigger &&
        widget.shakeTrigger > 0 &&
        !GtMotion.reduceMotion(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (GtMotion.reduceMotion(context)) {
      return widget.child;
    }

    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = _controller.value;
        final dx = t == 0 || t == 1 ? 0.0 : math.sin(t * 4 * math.pi) * 5.0;
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
    );
  }
}

/// Task checkbox with Settle bounce, drawn checkmark, and 6 sparks (`m_tasks.dc.html`).
class GtSparkCheckbox extends StatefulWidget {
  const GtSparkCheckbox({
    super.key,
    required this.checked,
    required this.enabled,
    required this.semanticLabel,
    this.isBusy = false,
    this.onTap,
  });

  final bool checked;
  final bool enabled;
  final bool isBusy;
  final String semanticLabel;
  final VoidCallback? onTap;

  @override
  State<GtSparkCheckbox> createState() => _GtSparkCheckboxState();
}

class _GtSparkCheckboxState extends State<GtSparkCheckbox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
      value: widget.checked ? 1.0 : 0.0,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (GtMotion.reduceMotion(context)) {
      _controller.stop();
      _controller.value = widget.checked ? 1.0 : 0.0;
    }
  }

  @override
  void didUpdateWidget(covariant GtSparkCheckbox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.checked != oldWidget.checked) {
      if (GtMotion.reduceMotion(context)) {
        _controller.value = widget.checked ? 1.0 : 0.0;
      } else if (widget.checked) {
        _controller.forward(from: 0);
      } else {
        _controller.value = 0.0;
      }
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
    return Semantics(
      button: true,
      checked: widget.checked,
      enabled: widget.enabled && !widget.isBusy,
      label: widget.semanticLabel,
      child: InkResponse(
        onTap: widget.enabled && !widget.isBusy ? widget.onTap : null,
        radius: 24,
        child: SizedBox(
          width: 44,
          height: 44,
          child: widget.isBusy
              ? const Center(
                  child: GtRingSpinner(
                    size: 22,
                    color: GtColors.burgundy,
                    strokeWidth: 2.4,
                  ),
                )
              : AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    final t = _controller.value;
                    return CustomPaint(
                      painter: _SparkCheckPainter(
                        checked: widget.checked,
                        enabled: widget.enabled,
                        progress: t,
                        showSparks: !reduce && widget.checked && t > 0 && t < 1,
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

class _SparkCheckPainter extends CustomPainter {
  const _SparkCheckPainter({
    required this.checked,
    required this.enabled,
    required this.progress,
    required this.showSparks,
  });

  final bool checked;
  final bool enabled;
  final double progress;
  final bool showSparks;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    if (showSparks) {
      for (var i = 0; i < 6; i++) {
        final angle = (i * 60.0) * math.pi / 180.0;
        final dist = 10.0 + 14.0 * progress;
        final alpha = (1.0 - progress).clamp(0.0, 1.0);
        final sparkColor = i.isEven
            ? GtColors.burgundy
            : GtColors.statusCornflower;
        final pos = center + Offset(math.sin(angle), -math.cos(angle)) * dist;
        canvas.save();
        canvas.translate(pos.dx, pos.dy);
        canvas.rotate(angle);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: 4,
              height: 7 * (1 - progress * 0.5),
            ),
            const Radius.circular(2),
          ),
          Paint()..color = sparkColor.withValues(alpha: alpha),
        );
        canvas.restore();
      }
    }

    if (checked) {
      final popT = (progress / 0.7).clamp(0.0, 1.0);
      final scale = progress == 1.0
          ? 1.0
          : (0.4 + 0.6 * GtMotion.settle.transform(popT)).clamp(0.4, 1.18);
      final boxSize = 26.0 * scale;
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: boxSize, height: boxSize),
        const Radius.circular(9),
      );
      canvas.drawRRect(
        rect,
        Paint()..color = enabled ? GtColors.burgundy : GtColors.outlineInk,
      );

      final checkT = ((progress - 0.15) / 0.65).clamp(0.0, 1.0);
      final drawT = progress == 1.0 ? 1.0 : GtMotion.draw.transform(checkT);
      if (drawT > 0) {
        final path = Path()
          ..moveTo(center.dx - 6.5, center.dy + 0.5)
          ..lineTo(center.dx - 1.8, center.dy + 5.2)
          ..lineTo(center.dx + 7.2, center.dy - 4.8);
        final metric = path.computeMetrics().first;
        final extracted = metric.extractPath(0, metric.length * drawT);
        canvas.drawPath(
          extracted,
          Paint()
            ..color = GtColors.surfaceWhite
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.4
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      }
    } else {
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: 26, height: 26),
        const Radius.circular(9),
      );
      canvas.drawRRect(
        rect,
        Paint()
          ..color = enabled ? GtColors.outlineInk : GtColors.mutedBorder
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SparkCheckPainter oldDelegate) {
    return oldDelegate.checked != checked ||
        oldDelegate.enabled != enabled ||
        oldDelegate.progress != progress ||
        oldDelegate.showSparks != showSparks;
  }
}

/// Floating dark ink toast banner matching `m_tasks.dc.html`.
class GtToastBanner extends StatelessWidget {
  const GtToastBanner({
    super.key,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          color: GtColors.ink,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: GtColors.ink.withValues(alpha: 0.3),
              blurRadius: 30,
              offset: const Offset(0, 12),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
        child: Row(
          children: [
            const GtLogoMark(size: 28, inverted: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GtTheme.body(
                      size: 14,
                      weight: FontWeight.w700,
                      color: GtColors.surfaceWhite,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GtTheme.body(size: 13, color: GtColors.roseText),
                  ),
                ],
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(width: 8),
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  backgroundColor: GtColors.surfaceWhite.withValues(
                    alpha: 0.14,
                  ),
                  foregroundColor: GtColors.surfaceWhite,
                  minimumSize: const Size(64, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  actionLabel!,
                  style: GtTheme.body(
                    size: 14,
                    weight: FontWeight.w700,
                    color: GtColors.surfaceWhite,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
