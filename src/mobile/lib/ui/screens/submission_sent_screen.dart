import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../core/motion/gt_motion.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/submission_models.dart';
import '../widgets/gt_animations.dart';
import '../widgets/gt_states.dart';

/// S10 Submission sent confirmation & receipt (`m_submitted.dc.html`).
class SubmissionSentScreen extends StatefulWidget {
  const SubmissionSentScreen({
    super.key,
    required this.milestoneName,
    required this.version,
    required this.hasSupervisorAssigned,
  });

  final String milestoneName;
  final SubmissionVersion version;
  final bool hasSupervisorAssigned;

  @override
  State<SubmissionSentScreen> createState() => _SubmissionSentScreenState();
}

class _SubmissionSentScreenState extends State<SubmissionSentScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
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
    final v = widget.version;

    return Scaffold(
      backgroundColor: GtColors.offWhite,
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 295,
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  return CustomPaint(
                    painter: _SubmissionSentPainter(
                      progress: reduce ? 1.0 : _controller.value,
                      reduceMotion: reduce,
                      hasSupervisorAssigned: widget.hasSupervisorAssigned,
                    ),
                  );
                },
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 16),
                child: Column(
                  children: [
                    GtRiseIn(
                      delay: const Duration(milliseconds: 220),
                      child: Text(
                        'Submission sent',
                        textAlign: TextAlign.center,
                        style: GtTheme.display(size: 30, letterSpacing: -0.025),
                      ),
                    ),
                    const SizedBox(height: 6),
                    GtRiseIn(
                      delay: const Duration(milliseconds: 280),
                      child: Text(
                        widget.hasSupervisorAssigned
                            ? 'Your supervisor has been notified.'
                            : 'Saved. Awaiting supervisor assignment.',
                        textAlign: TextAlign.center,
                        style: GtTheme.body(size: 14, color: GtColors.mutedInk),
                      ),
                    ),
                    const SizedBox(height: 20),
                    GtRiseIn(
                      delay: const Duration(milliseconds: 340),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
                        decoration: BoxDecoration(
                          color: GtColors.surfaceWhite,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: GtColors.cardBorder),
                        ),
                        child: Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.only(bottom: 12),
                              decoration: const BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    color: GtColors.cardBorder,
                                  ),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'RECEIPT',
                                    style: GtTheme.body(
                                      size: 12,
                                      weight: FontWeight.w700,
                                      color: GtColors.mutedInk,
                                      letterSpacing: 1.2,
                                    ),
                                  ),
                                  Text(
                                    v.receiptCode,
                                    style: GtTheme.body(
                                      size: 13,
                                      weight: FontWeight.w700,
                                      tabular: true,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            _ReceiptRow(
                              label: 'Milestone',
                              child: Text(
                                widget.milestoneName,
                                style: GtTheme.body(
                                  size: 14,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const Divider(),
                            _ReceiptRow(
                              label: 'Version',
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: GtStatusChip(
                                  label: 'v${v.versionNumber}',
                                  foreground: GtColors.burgundy,
                                  background: GtColors.softBlush,
                                  icon: Icons.layers_outlined,
                                ),
                              ),
                            ),
                            const Divider(),
                            _ReceiptRow(
                              label: v.sourceType == 'file' ? 'File' : 'Link',
                              child: Text(
                                v.displaySource,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GtTheme.body(
                                  size: 14,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const Divider(),
                            _ReceiptRow(
                              label: 'Sent',
                              child: Text(
                                DateFormat('EEE d MMM · HH:mm')
                                    .format(v.submittedAt.toLocal()),
                                style: GtTheme.body(size: 14),
                              ),
                            ),
                            const Divider(),
                            _ReceiptRow(
                              label: 'Timing',
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: v.isLate
                                    ? const GtLateBadge()
                                    : const GtStatusChip(
                                        label: 'On time',
                                        foreground: GtColors.statusNavyDeep,
                                        background: GtColors.statusBlueBg,
                                        icon:
                                            Icons.check_circle_outline_rounded,
                                      ),
                              ),
                            ),
                            const Divider(),
                            const _ReceiptRow(
                              label: 'Status',
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: GtStatusChip(
                                  label: 'Submitted · awaiting review',
                                  foreground: GtColors.statusCobalt,
                                  background: GtColors.statusBlueBg,
                                  icon: Icons.hourglass_top_rounded,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 22),
              child: Row(
                children: [
                  if (!reduce) ...[
                    Expanded(
                      child: SizedBox(
                        height: 52,
                        child: OutlinedButton(
                          onPressed: _replay,
                          child: const Text('Replay'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Done'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  const _ReceiptRow({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: GtTheme.body(size: 14, color: GtColors.mutedInk),
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _SubmissionSentPainter extends CustomPainter {
  const _SubmissionSentPainter({
    required this.progress,
    required this.reduceMotion,
    required this.hasSupervisorAssigned,
  });

  final double progress;
  final bool reduceMotion;
  final bool hasSupervisorAssigned;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 412.0;
    final sy = size.height / 330.0;
    canvas.save();
    canvas.scale(sx, sy);

    final bg = Path()
      ..moveTo(0, 0)
      ..lineTo(412, 0)
      ..lineTo(412, 270)
      ..cubicTo(330, 320, 250, 260, 170, 296)
      ..cubicTo(90, 332, 40, 340, 0, 320)
      ..close();
    canvas.drawPath(bg, Paint()..color = GtColors.surfaceWhite);

    final arcT = reduceMotion
        ? 1.0
        : GtMotion.draw.transform((progress / 0.45).clamp(0.0, 1.0));
    final checkT = reduceMotion
        ? 1.0
        : GtMotion.draw.transform(((progress - 0.42) / 0.2).clamp(0.0, 1.0));

    // Expanding soft halo ring (m_submitted.dc.html)
    if (!reduceMotion) {
      final haloT = ((progress - 0.48) / 0.42).clamp(0.0, 1.0);
      if (haloT > 0 && haloT < 1) {
        canvas.drawCircle(
          const Offset(206, 170),
          70 * (0.85 + 0.55 * haloT),
          Paint()
            ..color = GtColors.softBlush.withValues(alpha: (1 - haloT) * 0.55),
        );
      }
    }

    // Curved delivery path to supervisor badge
    final flightPath = Path()
      ..moveTo(206, 170)
      ..cubicTo(260, 120, 300, 90, 330, 64);
    final pathT = reduceMotion
        ? 1.0
        : GtMotion.draw.transform(((progress - 0.52) / 0.3).clamp(0.0, 1.0));
    if (pathT > 0 && hasSupervisorAssigned) {
      final m = flightPath.computeMetrics().first;
      canvas.drawPath(
        m.extractPath(0, m.length * pathT),
        Paint()
          ..color = GtColors.burgundy.withValues(alpha: 0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..strokeCap = StrokeCap.round,
      );
    }

    canvas.drawCircle(
      const Offset(206, 170),
      70,
      Paint()..color = GtColors.softBlush,
    );
    canvas.drawCircle(
      const Offset(206, 170),
      54,
      Paint()
        ..color = GtColors.cardBorder
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8,
    );

    if (arcT > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(206, 170), radius: 54),
        -math.pi / 4,
        -7 * math.pi / 4 * arcT,
        false,
        Paint()
          ..color = GtColors.burgundy
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round,
      );
    }

    if (checkT > 0) {
      final check = Path()
        ..moveTo(184, 171)
        ..lineTo(199, 186)
        ..lineTo(229, 154);
      final metric = check.computeMetrics().first;
      canvas.drawPath(
        metric.extractPath(0, metric.length * checkT),
        Paint()
          ..color = GtColors.burgundy
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // Subtle geometric accents matching m_submitted.dc.html
    final accentT = reduceMotion
        ? 1.0
        : GtMotion.settle
              .transform(((progress - 0.62) / 0.22).clamp(0.0, 1.0))
              .clamp(0.0, 1.14);
    if (accentT > 0) {
      canvas.drawCircle(
        const Offset(96, 90),
        5 * accentT,
        Paint()..color = GtColors.statusCornflower,
      );
      canvas.drawCircle(
        const Offset(70, 200),
        3.5 * accentT,
        Paint()..color = GtColors.burgundy,
      );
      final diamond = Path()
        ..moveTo(126, 244)
        ..lineTo(132, 250)
        ..lineTo(126, 256)
        ..lineTo(120, 250)
        ..close();
      canvas.drawPath(
        diamond,
        Paint()..color = GtColors.burgundy.withValues(alpha: 0.55),
      );
    }

    // Flying document trail & badge
    if (!reduceMotion) {
      final flyT = ((progress - 0.55) / 0.35).clamp(0.0, 1.0);
      if (flyT > 0 && flyT < 1) {
        final pos = Offset.lerp(
          const Offset(206, 168),
          const Offset(336, 58),
          flyT,
        )!;
        final alpha = flyT < 0.25 ? flyT / 0.25 : (1 - flyT) / 0.75;
        canvas.save();
        canvas.translate(pos.dx, pos.dy);
        canvas.scale(0.8 - 0.4 * flyT);
        final rect = RRect.fromRectAndRadius(
          const Rect.fromLTWH(-15, -19, 30, 38),
          const Radius.circular(5),
        );
        canvas.drawRRect(
          rect,
          Paint()..color = GtColors.surfaceWhite.withValues(alpha: alpha),
        );
        canvas.drawRRect(
          rect,
          Paint()
            ..color = GtColors.burgundy.withValues(alpha: alpha)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
        canvas.restore();
      }
    }

    // Supervisor badge at top-right + "Notified" pill (m_submitted.dc.html)
    if (hasSupervisorAssigned) {
      final supPop = reduceMotion
          ? 1.0
          : GtMotion.settle
                .transform(((progress - 0.72) / 0.22).clamp(0.0, 1.0))
                .clamp(0.0, 1.14);
      if (supPop > 0) {
        canvas.drawCircle(
          const Offset(336, 58),
          24 * supPop,
          Paint()..color = GtColors.statusNavy,
        );
        if (supPop > 0.6) {
          final tp = TextPainter(
            text: TextSpan(
              text: 'SV',
              style: GtTheme.body(
                size: 13,
                weight: FontWeight.w700,
                color: GtColors.surfaceWhite,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(canvas, Offset(336 - tp.width / 2, 58 - tp.height / 2));
        }
      }
      final pillPop = reduceMotion
          ? 1.0
          : GtMotion.settle
                .transform(((progress - 0.80) / 0.2).clamp(0.0, 1.0))
                .clamp(0.0, 1.14);
      if (pillPop > 0) {
        canvas.save();
        canvas.translate(336, 100);
        canvas.scale(pillPop, pillPop);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-36, -12, 72, 24),
            const Radius.circular(12),
          ),
          Paint()..color = GtColors.statusBlueBg,
        );
        final tp = TextPainter(
          text: TextSpan(
            text: 'Notified',
            style: GtTheme.body(
              size: 11,
              weight: FontWeight.w700,
              color: GtColors.statusCobalt,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
        canvas.restore();
      }
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SubmissionSentPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.hasSupervisorAssigned != hasSupervisorAssigned;
  }
}
