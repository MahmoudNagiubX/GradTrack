import 'package:flutter/material.dart';

import '../../core/motion/gt_motion.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../widgets/gt_illustrations.dart';
import '../widgets/gt_logo.dart';

class _OnboardingCopy {
  const _OnboardingCopy({
    required this.eyebrow,
    required this.title,
    required this.body,
  });

  final String eyebrow;
  final String title;
  final String body;
}

/// A01 Onboarding flow (`m_onboarding.dc.html`):
/// 3 animated steps with custom vector illustrations, dot indicator, and Skip/Back/Next.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onComplete});

  final VoidCallback onComplete;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with SingleTickerProviderStateMixin {
  static const List<_OnboardingCopy> _steps = <_OnboardingCopy>[
    _OnboardingCopy(
      eyebrow: '1 of 3 · Plan',
      title: 'See the whole project, milestone by milestone.',
      body: 'From team setup to final deliverables, follow every milestone, deadline, and review status in one clear track.',
    ),
    _OnboardingCopy(
      eyebrow: '2 of 3 · Collaborate',
      title: 'Split the work. Finish it together.',
      body: 'Your Team Lead assigns tasks, everyone updates their own progress, and team completion moves forward together.',
    ),
    _OnboardingCopy(
      eyebrow: '3 of 3 · Submit',
      title: 'Submit, get feedback, get approved.',
      body: 'Upload files or HTTPS links for each milestone, read your supervisor’s feedback, and submit revisions when changes are requested.',
    ),
  ];

  int _step = 0;
  int _slideDirection = 1;
  late final AnimationController _stepController;

  @override
  void initState() {
    super.initState();
    _stepController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1450),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (GtMotion.reduceMotion(context)) {
      _stepController.value = 1.0;
    } else if (!_stepController.isAnimating && _stepController.value == 0.0) {
      _stepController.forward();
    }
  }

  @override
  void dispose() {
    _stepController.dispose();
    super.dispose();
  }

  void _goTo(int next) {
    final clamped = next.clamp(0, _steps.length - 1);
    if (clamped == _step) return;
    setState(() {
      _slideDirection = clamped > _step ? 1 : -1;
      _step = clamped;
    });
    if (GtMotion.reduceMotion(context)) {
      _stepController.value = 1.0;
    } else {
      _stepController.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduce = GtMotion.reduceMotion(context);
    final copy = _steps[_step];
    final isLast = _step == _steps.length - 1;

    return Scaffold(
      backgroundColor: GtColors.offWhite,
      body: Stack(
        children: [
          // Curved white upper wave backdrop matching m_onboarding.dc.html
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 440,
            child: CustomPaint(painter: _OnboardingWavePainter()),
          ),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 12, 16, 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const GtWordmark(markSize: 28, fontSize: 18),
                      TextButton(
                        onPressed: widget.onComplete,
                        style: TextButton.styleFrom(
                          foregroundColor: GtColors.mutedInk,
                          minimumSize: const Size(48, 44),
                        ),
                        child: Text(
                          'Skip',
                          style: GtTheme.body(
                            size: 14,
                            weight: FontWeight.w600,
                            color: GtColors.mutedInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  flex: 4,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: AnimatedBuilder(
                        animation: _stepController,
                        builder: (context, _) {
                          return OnboardingIllustration(
                            step: _step,
                            progress: reduce ? 1.0 : _stepController.value,
                          );
                        },
                      ),
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(26, 8, 26, 8),
                    child: AnimatedSwitcher(
                      duration: GtMotion.durationOrZero(
                        context,
                        const Duration(milliseconds: 300),
                      ),
                      switchInCurve: GtMotion.standard,
                      switchOutCurve: Curves.easeOut,
                      transitionBuilder: (child, animation) {
                        if (reduce) {
                          return FadeTransition(
                            opacity: animation,
                            child: child,
                          );
                        }
                        final isIncoming = child.key == ValueKey<int>(_step);
                        return FadeTransition(
                          opacity: animation,
                          child: AnimatedBuilder(
                            animation: animation,
                            child: child,
                            builder: (context, inner) {
                              final offsetX = isIncoming
                                  ? _slideDirection *
                                        28.0 *
                                        (1.0 - animation.value)
                                  : 0.0;
                              return Transform.translate(
                                offset: Offset(offsetX, 0),
                                child: inner,
                              );
                            },
                          ),
                        );
                      },
                      child: Column(
                        key: ValueKey<int>(_step),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            copy.eyebrow.toUpperCase(),
                            style: GtTheme.body(
                              size: 12,
                              weight: FontWeight.w700,
                              color: GtColors.burgundy,
                              letterSpacing: 1.4,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            copy.title,
                            style: GtTheme.display(
                              size: 28,
                              height: 1.12,
                              letterSpacing: -0.025,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            copy.body,
                            style: GtTheme.body(
                              size: 15,
                              color: GtColors.mutedInk,
                              height: 1.48,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 8, 22, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        label: 'Step ${_step + 1} of 3',
                        child: Row(
                          children: List.generate(3, (index) {
                            final active = index == _step;
                            final completed = index <= _step;
                            return AnimatedContainer(
                              duration: GtMotion.durationOrZero(
                                context,
                                const Duration(milliseconds: 280),
                              ),
                              curve: GtMotion.standard,
                              margin: const EdgeInsets.only(right: 6),
                              height: 8,
                              width: active ? 28 : 8,
                              decoration: BoxDecoration(
                                color: completed
                                    ? GtColors.burgundy
                                    : GtColors.dotInactive,
                                borderRadius: BorderRadius.circular(9),
                              ),
                            );
                          }),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          if (_step > 0) ...[
                            SizedBox(
                              width: 56,
                              height: 56,
                              child: OutlinedButton(
                                onPressed: () => _goTo(_step - 1),
                                style: OutlinedButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  minimumSize: const Size(56, 56),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                ),
                                child: const Icon(
                                  Icons.arrow_back_rounded,
                                  size: 20,
                                  semanticLabel: 'Previous',
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: SizedBox(
                              height: 56,
                              child: FilledButton(
                                onPressed: isLast
                                    ? widget.onComplete
                                    : () => _goTo(_step + 1),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(isLast ? 'Get started' : 'Next'),
                                    if (!isLast) ...[
                                      const SizedBox(width: 8),
                                      const Icon(
                                        Icons.arrow_forward_rounded,
                                        size: 18,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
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

class _OnboardingWavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final wave = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height * 0.82)
      ..cubicTo(
        size.width * 0.78,
        size.height * 0.96,
        size.width * 0.56,
        size.height * 0.80,
        size.width * 0.40,
        size.height * 0.88,
      )
      ..cubicTo(
        size.width * 0.22,
        size.height * 0.96,
        size.width * 0.10,
        size.height,
        0,
        size.height * 0.96,
      )
      ..close();

    canvas.drawPath(wave, Paint()..color = GtColors.surfaceWhite);

    final accentLine = Path()
      ..moveTo(-10, size.height * 0.90)
      ..cubicTo(
        size.width * 0.18,
        size.height * 0.80,
        size.width * 0.34,
        size.height * 0.98,
        size.width * 0.54,
        size.height * 0.88,
      )
      ..cubicTo(
        size.width * 0.78,
        size.height * 0.76,
        size.width * 0.92,
        size.height * 0.80,
        size.width + 18,
        size.height * 0.82,
      );

    canvas.drawPath(
      accentLine,
      Paint()
        ..color = GtColors.burgundy.withValues(alpha: 0.18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
