import 'package:flutter/widgets.dart';

/// Motion curves, durations, and reduced-motion utilities from motion_spec.dc.html.
abstract final class GtMotion {
  /// Standard curve: entrances, sheets, toasts (220-260 ms, rises 500-600 ms).
  static const Curve standard = Cubic(0.2, 0.7, 0.2, 1.0);

  /// Draw curve: rings, paths, bars, checks (350-1400 ms).
  static const Curve draw = Cubic(0.65, 0.0, 0.35, 1.0);

  /// Settle curve: nodes, checkboxes, seals (overshoot <= 14%).
  static const Curve settle = Cubic(0.3, 1.4, 0.6, 1.0);

  static const Duration microDuration = Duration(milliseconds: 150);
  static const Duration standardDuration = Duration(milliseconds: 220);
  static const Duration sheetDuration = Duration(milliseconds: 260);
  static const Duration pageTransitionDuration = Duration(milliseconds: 300);
  static const Duration riseDuration = Duration(milliseconds: 550);
  static const Duration ringDuration = Duration(milliseconds: 1400);
  static const Duration splashTotalDuration = Duration(milliseconds: 2200);
  static const Duration checkDuration = Duration(milliseconds: 350);
  static const Duration shakeDuration = Duration(milliseconds: 350);
  static const Duration sealDuration = Duration(milliseconds: 700);
  static const Duration undoToastDuration = Duration(seconds: 4);

  /// Respects OS-level reduced-motion and accessibility animation preferences.
  static bool reduceMotion(BuildContext context) {
    final mq = MediaQuery.maybeOf(context);
    if (mq == null) return false;
    return mq.disableAnimations || mq.accessibleNavigation;
  }

  static Duration durationOrZero(BuildContext context, Duration duration) {
    return reduceMotion(context) ? Duration.zero : duration;
  }
}
