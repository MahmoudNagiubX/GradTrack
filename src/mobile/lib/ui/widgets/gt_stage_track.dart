import 'package:flutter/material.dart';

import '../../core/motion/gt_motion.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';

class GtTrackNode {
  const GtTrackNode({
    required this.label,
    required this.isCompleted,
    required this.isCurrent,
  });

  final String label;
  final bool isCompleted;
  final bool isCurrent;
}

/// Milestone / lifecycle stage track with animated line fill, staggered node pops,
/// and pulsing active stage indicator (`m_home.dc.html` & `m_approved.dc.html`).
class GtStageTrack extends StatefulWidget {
  const GtStageTrack({
    super.key,
    required this.nodes,
    this.onDark = true,
    this.startLabel,
    this.currentLabel,
    this.endLabel,
  });

  final List<GtTrackNode> nodes;
  final bool onDark;
  final String? startLabel;
  final String? currentLabel;
  final String? endLabel;

  @override
  State<GtStageTrack> createState() => _GtStageTrackState();
}

class _GtStageTrackState extends State<GtStageTrack>
    with TickerProviderStateMixin {
  late final AnimationController _entryController;
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..forward();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (GtMotion.reduceMotion(context)) {
      _pulseController.stop();
      _entryController.value = 1.0;
    } else if (!_pulseController.isAnimating) {
      _pulseController.repeat();
    }
  }

  @override
  void dispose() {
    _entryController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.nodes.isEmpty) {
      final lineColor = widget.onDark
          ? GtColors.offWhite.withValues(alpha: 0.25)
          : GtColors.cardBorder;
      final dotFill = widget.onDark ? GtColors.burgundy : GtColors.surfaceWhite;
      final dotBorder = widget.onDark
          ? GtColors.offWhite.withValues(alpha: 0.45)
          : GtColors.mutedBorder;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 22,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned(
                  left: 8,
                  right: 8,
                  child: Container(
                    height: 2,
                    decoration: BoxDecoration(
                      color: lineColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: List.generate(5, (i) {
                    return Container(
                      width: i == 0 ? 13 : 11,
                      height: i == 0 ? 13 : 11,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: dotFill,
                        border: Border.all(color: dotBorder, width: 1.8),
                      ),
                    );
                  }),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                Icons.flag_outlined,
                size: 13,
                color: widget.onDark ? GtColors.roseText : GtColors.mutedInk,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Milestones appear along this track',
                  style: GtTheme.body(
                    size: 11.5,
                    weight: FontWeight.w500,
                    color: widget.onDark
                        ? GtColors.roseText
                        : GtColors.mutedInk,
                  ),
                ),
              ),
            ],
          ),
        ],
      );
    }

    final reduce = GtMotion.reduceMotion(context);
    final activeColor = widget.onDark ? GtColors.offWhite : GtColors.burgundy;
    final trackBgColor = widget.onDark
        ? GtColors.offWhite.withValues(alpha: 0.22)
        : GtColors.softDivider;
    final inactiveNodeBg = widget.onDark
        ? GtColors.burgundy
        : GtColors.surfaceWhite;
    final inactiveBorder = widget.onDark
        ? GtColors.offWhite.withValues(alpha: 0.45)
        : GtColors.cardBorder;

    final currentIdx = widget.nodes.indexWhere((n) => n.isCurrent);
    final completedCount = widget.nodes.where((n) => n.isCompleted).length;
    final double targetFill;
    if (widget.nodes.length <= 1) {
      targetFill = completedCount > 0 ? 1.0 : 0.0;
    } else if (currentIdx >= 0) {
      targetFill = currentIdx / (widget.nodes.length - 1);
    } else {
      targetFill = (completedCount / widget.nodes.length).clamp(0.0, 1.0);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 28,
          child: AnimatedBuilder(
            animation: Listenable.merge([_entryController, _pulseController]),
            builder: (context, _) {
              final fillProgress = reduce
                  ? targetFill
                  : targetFill *
                        GtMotion.draw.transform(
                          (_entryController.value / 0.9).clamp(0.0, 1.0),
                        );
              final pulse = reduce ? 0.0 : _pulseController.value;

              return Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    left: 8,
                    right: 8,
                    child: Container(
                      height: 3,
                      decoration: BoxDecoration(
                        color: trackBgColor,
                        borderRadius: BorderRadius.circular(3),
                      ),
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: fillProgress,
                        child: Container(
                          height: 3,
                          decoration: BoxDecoration(
                            color: activeColor,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(widget.nodes.length, (i) {
                      final node = widget.nodes[i];
                      final double dotSize = node.isCurrent ? 16 : 13;
                      final start = (0.15 + i * 0.06).clamp(0.0, 0.75);
                      final localT = reduce
                          ? 1.0
                          : ((_entryController.value - start) / 0.25).clamp(
                              0.0,
                              1.0,
                            );
                      final scale = reduce
                          ? 1.0
                          : GtMotion.settle.transform(localT).clamp(0.0, 1.2);

                      final fill = node.isCompleted || node.isCurrent;

                      return Transform.scale(
                        scale: scale,
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              if (node.isCurrent && !reduce)
                                Container(
                                  width: dotSize + 10 * pulse,
                                  height: dotSize + 10 * pulse,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: activeColor.withValues(
                                        alpha: (1 - pulse) * 0.55,
                                      ),
                                      width: 2,
                                    ),
                                  ),
                                ),
                              Container(
                                width: dotSize,
                                height: dotSize,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: fill
                                      ? (widget.onDark
                                            ? GtColors.offWhite
                                            : (node.isCompleted
                                                  ? GtColors.burgundy
                                                  : GtColors.surfaceWhite))
                                      : inactiveNodeBg,
                                  border: Border.all(
                                    color: fill ? activeColor : inactiveBorder,
                                    width: node.isCurrent ? 2.5 : 2,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              );
            },
          ),
        ),
        if (widget.startLabel != null ||
            widget.currentLabel != null ||
            widget.endLabel != null) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.startLabel ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GtTheme.body(
                    size: 11,
                    color: widget.onDark
                        ? GtColors.roseText
                        : GtColors.mutedInk,
                  ),
                ),
              ),
              if (widget.currentLabel != null)
                Expanded(
                  child: Text(
                    widget.currentLabel!,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GtTheme.body(
                      size: 11,
                      weight: FontWeight.w700,
                      color: widget.onDark
                          ? GtColors.surfaceWhite
                          : GtColors.burgundy,
                    ),
                  ),
                ),
              Expanded(
                child: Text(
                  widget.endLabel ?? '',
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GtTheme.body(
                    size: 11,
                    color: widget.onDark
                        ? GtColors.roseText
                        : GtColors.mutedInk,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
