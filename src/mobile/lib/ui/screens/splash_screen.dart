import 'package:flutter/material.dart';

import '../../core/motion/gt_motion.dart';
import '../../core/theme/gt_colors.dart';
import '../../core/theme/gt_theme.dart';
import '../../state/session_controller.dart';
import '../widgets/gt_animations.dart';
import '../widgets/gt_illustrations.dart';
import '../widgets/gt_logo.dart';
import '../widgets/gt_states.dart';

/// A00 Splash screen (`m_splash.dc.html`):
/// Animated 4-phase GradTrack G-track logo reveal on burgundy `#A60405`,
/// paired with real session bootstrap via `GET /auth/me`.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    required this.session,
    this.autoBootstrap = true,
  });

  final SessionController session;
  final bool autoBootstrap;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _animationFinished = false;

  @override
  void initState() {
    super.initState();
    _controller =
        AnimationController(vsync: this, duration: GtMotion.splashTotalDuration)
          ..addStatusListener((status) {
            if (status == AnimationStatus.completed && mounted) {
              setState(() => _animationFinished = true);
            }
          });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (GtMotion.reduceMotion(context)) {
        _controller.value = 1.0;
        setState(() => _animationFinished = true);
      } else {
        _controller.forward();
      }
      if (widget.autoBootstrap) {
        widget.session.bootstrap(navigateWhenDone: false);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _replay() {
    if (GtMotion.reduceMotion(context)) return;
    setState(() => _animationFinished = false);
    _controller.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final reduce = GtMotion.reduceMotion(context);

    return ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) {
        final isBootstrapping = widget.session.isBootstrapping;
        final error = widget.session.bootstrapError;
        final showContinue =
            (_animationFinished || reduce) && !isBootstrapping && error == null;

        return Scaffold(
          backgroundColor: GtColors.burgundy,
          body: Stack(
            children: [
              AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  return SplashRoadBackground(
                    progress: reduce ? 1.0 : _controller.value,
                  );
                },
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
                  child: Column(
                    children: [
                      const Spacer(flex: 3),
                      AnimatedBuilder(
                        animation: _controller,
                        builder: (context, _) {
                          final t = reduce ? 1.0 : _controller.value;

                          // 0-350ms (0..0.16): tile scales in
                          final tileT = (t / 0.16).clamp(0.0, 1.0);
                          final tileScale = reduce
                              ? 1.0
                              : GtMotion.settle
                                    .transform(tileT)
                                    .clamp(0.0, 1.14);

                          // 350-1350ms (0.16..0.61): G ring draws
                          final drawT = ((t - 0.16) / 0.45).clamp(0.0, 1.0);
                          final drawProgress = reduce
                              ? 1.0
                              : GtMotion.draw.transform(drawT);

                          // 1300ms (0.59..0.72): node lands + pulse
                          final nodeT = ((t - 0.59) / 0.13).clamp(0.0, 1.0);
                          final nodeScale = reduce
                              ? 1.0
                              : GtMotion.settle
                                    .transform(nodeT)
                                    .clamp(0.0, 1.14);
                          final pulseT = ((t - 0.62) / 0.32).clamp(0.0, 1.0);

                          // 1350-2150ms (0.61..0.95): wordmark wipes L->R
                          final wipeT = ((t - 0.61) / 0.32).clamp(0.0, 1.0);
                          final wipeProgress = reduce
                              ? 1.0
                              : GtMotion.draw.transform(wipeT);

                          // 1750ms+ (0.78..1.0): tagline rises
                          final tagT = ((t - 0.78) / 0.22).clamp(0.0, 1.0);
                          final tagProgress = reduce
                              ? 1.0
                              : GtMotion.standard.transform(tagT);

                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Transform.scale(
                                scale: tileScale,
                                child: GtLogoMark(
                                  size: 112,
                                  inverted: true,
                                  drawProgress: drawProgress,
                                  nodeScale: nodeScale,
                                  pulseProgress: reduce ? 0 : pulseT,
                                ),
                              ),
                              const SizedBox(height: 22),
                              ClipRect(
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: wipeProgress.clamp(0.001, 1.0),
                                  child: RichText(
                                    text: TextSpan(
                                      style: GtTheme.display(
                                        size: 40,
                                        weight: FontWeight.w800,
                                        letterSpacing: -0.04,
                                        color: GtColors.surfaceWhite,
                                        height: 1.0,
                                      ),
                                      children: const [
                                        TextSpan(text: 'Grad'),
                                        TextSpan(
                                          text: 'Track',
                                          style: TextStyle(
                                            color: GtColors.roseText,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Opacity(
                                opacity: tagProgress.clamp(0.0, 1.0),
                                child: Transform.translate(
                                  offset: Offset(0, 16 * (1 - tagProgress)),
                                  child: SizedBox(
                                    width: 260,
                                    child: Text(
                                      'Your graduation project, organized from start to finish.',
                                      textAlign: TextAlign.center,
                                      style: GtTheme.body(
                                        size: 15,
                                        color: GtColors.roseText,
                                        height: 1.45,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      const Spacer(flex: 3),
                      AnimatedBuilder(
                        animation: _controller,
                        builder: (context, _) {
                          final t = reduce ? 1.0 : _controller.value;
                          final subT = ((t - 0.72) / 0.24).clamp(0.0, 1.0);
                          final subProgress = reduce
                              ? 1.0
                              : GtMotion.standard.transform(subT);
                          return Opacity(
                            opacity: subProgress.clamp(0.0, 1.0),
                            child: Transform.translate(
                              offset: Offset(0, 12 * (1 - subProgress)),
                              child: Text(
                                'One team. Clear milestones. Every revision.',
                                textAlign: TextAlign.center,
                                style: GtTheme.body(
                                  size: 12,
                                  color: GtColors.roseText,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 20),
                      if (error != null) ...[
                        GtErrorBanner(
                          message: error,
                          onRetry: () =>
                              widget.session.bootstrap(navigateWhenDone: false),
                        ),
                        const SizedBox(height: 10),
                        TextButton(
                          onPressed: () => widget.session.signOut(),
                          style: TextButton.styleFrom(
                            foregroundColor: GtColors.surfaceWhite,
                          ),
                          child: const Text('Go to Sign In'),
                        ),
                      ] else if (showContinue)
                        GtRiseIn(
                          offsetY: 12,
                          child: SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: FilledButton(
                              onPressed: widget.session.proceedFromSplash,
                              style: FilledButton.styleFrom(
                                backgroundColor: GtColors.offWhite,
                                foregroundColor: GtColors.burgundy,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    widget.session.isAuthenticated
                                        ? 'Open workspace'
                                        : 'Continue',
                                    style: GtTheme.body(
                                      size: 16,
                                      weight: FontWeight.w700,
                                      color: GtColors.burgundy,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 18,
                                    color: GtColors.burgundy,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                      else
                        SizedBox(
                          height: 52,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const GtRingSpinner(
                                size: 20,
                                color: GtColors.offWhite,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                isBootstrapping
                                    ? 'Checking your session…'
                                    : 'Opening your workspace…',
                                style: GtTheme.body(
                                  size: 13,
                                  color: GtColors.roseText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 8),
                      if (!reduce)
                        TextButton(
                          onPressed: _replay,
                          style: TextButton.styleFrom(
                            foregroundColor: GtColors.roseText,
                            minimumSize: const Size(48, 44),
                          ),
                          child: Text(
                            'Replay animation',
                            style:
                                GtTheme.body(
                                  size: 13,
                                  weight: FontWeight.w500,
                                  color: GtColors.roseText,
                                ).copyWith(
                                  decoration: TextDecoration.underline,
                                  decorationColor: GtColors.roseText,
                                ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
