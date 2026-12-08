import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/motion/gt_motion.dart';
import '../../core/storage/picked_file_helper.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../data/models/task_models.dart';
import 'gt_animations.dart';
import 'gt_illustrations.dart';
import 'gt_logo.dart';

class GtStatusChip extends StatelessWidget {
  const GtStatusChip({
    super.key,
    required this.label,
    required this.foreground,
    required this.background,
    this.icon,
  });

  final String label;
  final Color foreground;
  final Color background;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: foreground),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GtTheme.body(
                size: 12,
                weight: FontWeight.w700,
                color: foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class GtPriorityBars extends StatelessWidget {
  const GtPriorityBars({
    super.key,
    required this.activeBars,
    required this.label,
    required this.color,
    this.showLabel = true,
  });

  factory GtPriorityBars.fromTaskPriority(
    TaskPriority priority, {
    Key? key,
    bool showLabel = true,
  }) {
    switch (priority) {
      case TaskPriority.low:
        return GtPriorityBars(
          key: key,
          activeBars: 1,
          label: priority.label,
          color: GtColors.mutedInk,
          showLabel: showLabel,
        );
      case TaskPriority.medium:
        return GtPriorityBars(
          key: key,
          activeBars: 2,
          label: priority.label,
          color: GtColors.statusCobalt,
          showLabel: showLabel,
        );
      case TaskPriority.high:
        return GtPriorityBars(
          key: key,
          activeBars: 3,
          label: priority.label,
          color: GtColors.burgundy,
          showLabel: showLabel,
        );
    }
  }

  final int activeBars;
  final String label;
  final Color color;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    const heights = <double>[6, 9, 12];
    return Semantics(
      label: '$label priority',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(3, (index) {
              final active = index < activeBars;
              return Container(
                width: 3,
                height: heights[index],
                margin: EdgeInsets.only(right: index < 2 ? 2 : 0),
                decoration: BoxDecoration(
                  color: active ? color : GtColors.cardBorder,
                  borderRadius: BorderRadius.circular(1.5),
                ),
              );
            }),
          ),
          if (showLabel) ...[
            const SizedBox(width: 5),
            Text(
              label,
              style: GtTheme.body(
                size: 12,
                weight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class GtLateBadge extends StatelessWidget {
  const GtLateBadge({super.key, this.label = 'LATE'});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: GtColors.supportingRed,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.schedule_rounded,
            size: 12,
            color: GtColors.surfaceWhite,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: GtTheme.body(
              size: 11.5,
              weight: FontWeight.w800,
              color: GtColors.surfaceWhite,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }
}

class GtSkeletonBox extends StatefulWidget {
  const GtSkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = 10,
  });

  final double? width;
  final double height;
  final double borderRadius;

  @override
  State<GtSkeletonBox> createState() => _GtSkeletonBoxState();
}

class _GtSkeletonBoxState extends State<GtSkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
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
    final radius = BorderRadius.circular(widget.borderRadius);
    if (GtMotion.reduceMotion(context)) {
      return Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: GtColors.skeletonBase,
          borderRadius: radius,
        ),
      );
    }

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final offset = -1.0 + 2.0 * _controller.value;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: radius,
            gradient: LinearGradient(
              begin: Alignment(offset - 1.0, 0),
              end: Alignment(offset + 1.0, 0),
              colors: const [
                GtColors.skeletonBase,
                GtColors.skeletonHighlight,
                GtColors.skeletonBase,
              ],
            ),
          ),
        );
      },
    );
  }
}

class GtSkeletonCard extends StatelessWidget {
  const GtSkeletonCard({super.key, this.lines = 3});

  final int lines;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: GtColors.surfaceWhite,
        borderRadius: BorderRadius.circular(GtTheme.radiusCard),
        border: Border.all(color: GtColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const GtSkeletonBox(width: 110, height: 12, borderRadius: 6),
          const SizedBox(height: 12),
          const GtSkeletonBox(height: 18, borderRadius: 8),
          if (lines >= 2) ...[
            const SizedBox(height: 10),
            const GtSkeletonBox(width: 220, height: 14, borderRadius: 7),
          ],
          if (lines >= 3) ...[
            const SizedBox(height: 14),
            const GtSkeletonBox(width: 140, height: 12, borderRadius: 6),
          ],
        ],
      ),
    );
  }
}

class GtInitialsAvatar extends StatelessWidget {
  const GtInitialsAvatar({
    super.key,
    required this.displayName,
    this.size = 44,
    this.background = GtColors.burgundy,
    this.foreground = GtColors.surfaceWhite,
    this.fontSize,
  });

  final String displayName;
  final double size;
  final Color background;
  final Color foreground;
  final double? fontSize;

  static String initialsFor(String name) {
    final stripEdgePunctuation = RegExp(
      r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$',
      unicode: true,
    );
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .map((p) => p.replaceAll(stripEdgePunctuation, ''))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first
          .substring(0, parts.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: background, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Text(
        initialsFor(displayName),
        style: GtTheme.body(
          size: fontSize ?? (size * 0.34),
          weight: FontWeight.w700,
          color: foreground,
        ),
      ),
    );
  }
}

class GtLoadingState extends StatelessWidget {
  const GtLoadingState({super.key, this.message = 'Loading workspace…'});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const GtRingSpinner(
              size: 36,
              color: GtColors.burgundy,
              strokeWidth: 3.5,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: GtTheme.body(
                size: 14,
                weight: FontWeight.w500,
                color: GtColors.mutedInk,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class GtEmptyState extends StatelessWidget {
  const GtEmptyState({
    super.key,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.icon = Icons.inbox_outlined,
    this.artKind,
    this.illustration,
    this.artSize = 132,
    this.minCardHeight,
  });

  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData icon;
  final GtEmptyArtKind? artKind;
  final Widget? illustration;
  final double artSize;
  final double? minCardHeight;

  @override
  Widget build(BuildContext context) {
    final Widget artwork =
        illustration ??
        (artKind != null
            ? GtEmptyIllustration(kind: artKind!, size: artSize)
            : Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: GtColors.softBlush,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: GtColors.cardBorder.withValues(alpha: 0.7),
                  ),
                ),
                child: Icon(icon, color: GtColors.burgundy, size: 28),
              ));

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: GtRiseIn(
          offsetY: 12,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Container(
              key: const Key('gt_empty_state_card'),
              width: double.infinity,
              constraints: BoxConstraints(minHeight: minCardHeight ?? 0),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: GtColors.surfaceWhite,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: GtColors.cardBorder),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: minCardHeight == null
                    ? MainAxisAlignment.start
                    : MainAxisAlignment.center,
                children: [
                  artwork,
                  const SizedBox(height: 14),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: GtTheme.display(size: 18),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: GtTheme.body(size: 14, color: GtColors.mutedInk),
                  ),
                  if (actionLabel != null && onAction != null) ...[
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: onAction,
                      child: Text(actionLabel!),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class GtErrorBanner extends StatelessWidget {
  const GtErrorBanner({
    super.key,
    required this.message,
    this.onRetry,
    this.retryLabel = 'Retry',
  });

  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: GtColors.errorBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: GtColors.supportingRed.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: GtColors.supportingRed,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: GtTheme.body(
                size: 13,
                weight: FontWeight.w600,
                color: GtColors.supportingRed,
              ),
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: GtColors.supportingRed,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                minimumSize: const Size(48, 36),
              ),
              child: Text(retryLabel),
            ),
          ],
        ],
      ),
    );
  }
}

class GtErrorState extends StatelessWidget {
  const GtErrorState({
    super.key,
    required this.title,
    required this.message,
    this.onRetry,
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: GtColors.surfaceWhite,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: GtColors.cardBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: const BoxDecoration(
                  color: GtColors.errorBg,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.cloud_off_rounded,
                  color: GtColors.supportingRed,
                  size: 26,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: GtTheme.display(size: 18),
              ),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: GtTheme.body(size: 14, color: GtColors.mutedInk),
              ),
              if (onRetry != null) ...[
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Try again'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared verified private-download preview & Save-copy dialog for task
/// attachments and milestone submission files.
Future<void> showGtDownloadedFileDialog({
  required BuildContext context,
  required String filename,
  required String mediaType,
  required Uint8List bytes,
  String saveDialogTitle = 'Save file copy',
}) async {
  final isImage = mediaType.startsWith('image/');
  final isText =
      mediaType == 'text/plain' || filename.toLowerCase().endsWith('.txt');
  String? decodedText;
  if (isText) {
    final raw = utf8.decode(bytes, allowMalformed: true);
    decodedText = raw.length > 6000
        ? '${raw.substring(0, 6000)}\n…(truncated)'
        : raw;
  }

  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: GtColors.surfaceWhite,
      title: Text(
        filename,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: GtTheme.display(size: 17),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${PickedFileHelper.formatByteSize(bytes.length)} · $mediaType',
              style: GtTheme.body(size: 12, color: GtColors.mutedInk),
            ),
            const SizedBox(height: 12),
            if (isImage)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: Image.memory(
                    bytes,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) => Text(
                      'Image preview unavailable for this file.',
                      style: GtTheme.body(size: 13, color: GtColors.mutedInk),
                    ),
                  ),
                ),
              )
            else if (decodedText != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: GtColors.offWhite,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: GtColors.cardBorder),
                ),
                child: SelectableText(
                  decodedText,
                  style: GtTheme.body(size: 12),
                ),
              )
            else
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: GtColors.offWhite,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: GtColors.cardBorder),
                ),
                child: Text(
                  'Verified private download (${PickedFileHelper.formatByteSize(bytes.length)}). Use Save copy to export this file.',
                  style: GtTheme.body(size: 13, color: GtColors.mutedInk),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            try {
              await FilePicker.saveFile(
                dialogTitle: saveDialogTitle,
                fileName: filename,
                bytes: bytes,
              );
            } catch (_) {
              if (!dialogContext.mounted) return;
              ScaffoldMessenger.of(dialogContext).showSnackBar(
                const SnackBar(
                  content: Text('File save dialog is unavailable here.'),
                ),
              );
            }
          },
          child: const Text('Save copy'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}
