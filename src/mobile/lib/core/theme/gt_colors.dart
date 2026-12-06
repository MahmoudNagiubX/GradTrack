import 'package:flutter/material.dart';

/// GradTrack visual palette extracted from the approved screen references.
abstract final class GtColors {
  static const Color burgundy = Color(0xFFA60405);
  static const Color burgundyGradientLight = Color(0xFFC0181F);
  static const Color burgundyGradientDark = Color(0xFF7E0204);
  static const Color supportingRed = Color(0xFF9C0000);
  static const Color accentCrimson = Color(0xFFE01E3C);
  static const Color deepBurgundy = Color(0xFF5E0A12);

  static const Color offWhite = Color(0xFFF5ECEB);
  static const Color softBlush = Color(0xFFF9E6E4);
  static const Color warmSurface = Color(0xFFF0E3E2);
  static const Color softDivider = Color(0xFFF0E3E2);
  static const Color cardBorder = Color(0xFFE6D8D7);
  static const Color mutedBorder = Color(0xFFC9B4B3);
  static const Color dotInactive = Color(0xFFDCC9C8);
  static const Color completedRowBg = Color(0xFFFBF6F5);
  static const Color skeletonBase = Color(0xFFEADDDC);
  static const Color skeletonHighlight = Color(0xFFF6EEED);
  static const Color disabledSurface = Color(0xFFEADFDE);
  static const Color disabledInk = Color(0xFF9C8B8D);

  static const Color ink = Color(0xFF35161B);
  static const Color mutedInk = Color(0xFF765E60);
  static const Color outlineInk = Color(0xFF8C6E72);
  static const Color roseText = Color(0xFFF6D9DA);
  static const Color roseChipInk = Color(0xFF7A343A);
  static const Color errorBg = Color(0xFFFBE8E8);
  static const Color surfaceWhite = Color(0xFFFFFFFF);

  // Status-only blues (never used for the GradTrack logo mark).
  static const Color statusNavy = Color(0xFF001F5B);
  static const Color statusNavyDeep = Color(0xFF043873);
  static const Color statusCobalt = Color(0xFF0D4ABC);
  static const Color statusBlueBg = Color(0xFFE9EFFA);
  static const Color statusCornflower = Color(0xFF6495ED);
  static const Color statusSoftBlue = Color(0xFFC9D6F2);

  static Color avatarColorForIndex(int index) {
    const colors = <Color>[burgundy, statusNavy, deepBurgundy, statusCobalt];
    return colors[index % colors.length];
  }
}
