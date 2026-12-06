import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../motion/gt_motion.dart';
import 'gt_colors.dart';

/// GradTrack theme using Manrope headings, Inter body, and approved brand tokens.
abstract final class GtTheme {
  static const double radiusSmall = 12.0;
  static const double radiusControl = 14.0;
  static const double radiusMedium = 16.0;
  static const double radiusCard = 20.0;
  static const double radiusFeatureCard = 26.0;
  static const double radiusModal = 28.0;
  static const double radiusPill = 999.0;

  /// Canonical page transition (300ms fade + subtle 8px slide; instant under reduced motion).
  static Route<T> pageRoute<T>({required WidgetBuilder builder}) {
    return PageRouteBuilder<T>(
      transitionDuration: GtMotion.pageTransitionDuration,
      reverseTransitionDuration: GtMotion.standardDuration,
      pageBuilder: (context, _, _) => builder(context),
      transitionsBuilder: (context, animation, _, child) {
        if (GtMotion.reduceMotion(context)) {
          return child;
        }
        final curved = CurvedAnimation(
          parent: animation,
          curve: GtMotion.standard,
        );
        return FadeTransition(
          opacity: curved,
          child: AnimatedBuilder(
            animation: curved,
            child: child,
            builder: (context, inner) {
              return Transform.translate(
                offset: Offset(0, 8.0 * (1.0 - curved.value)),
                child: inner,
              );
            },
          ),
        );
      },
    );
  }

  static TextStyle display({
    double size = 28,
    FontWeight weight = FontWeight.w800,
    Color color = GtColors.ink,
    double? height,
    double letterSpacing = -0.025,
    bool tabular = false,
  }) {
    return GoogleFonts.manrope(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: size * letterSpacing,
      fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
    );
  }

  static TextStyle body({
    double size = 14,
    FontWeight weight = FontWeight.w400,
    Color color = GtColors.ink,
    double? height,
    double? letterSpacing,
    bool tabular = false,
  }) {
    return GoogleFonts.inter(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
      fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
    );
  }

  static ThemeData light() {
    final baseTextTheme = GoogleFonts.interTextTheme().apply(
      bodyColor: GtColors.ink,
      displayColor: GtColors.ink,
    );

    final colorScheme = const ColorScheme.light(
      primary: GtColors.burgundy,
      onPrimary: GtColors.surfaceWhite,
      primaryContainer: GtColors.softBlush,
      onPrimaryContainer: GtColors.burgundy,
      secondary: GtColors.statusNavy,
      onSecondary: GtColors.surfaceWhite,
      secondaryContainer: GtColors.statusBlueBg,
      onSecondaryContainer: GtColors.statusNavy,
      error: GtColors.supportingRed,
      onError: GtColors.surfaceWhite,
      errorContainer: GtColors.errorBg,
      onErrorContainer: GtColors.supportingRed,
      surface: GtColors.surfaceWhite,
      onSurface: GtColors.ink,
      onSurfaceVariant: GtColors.mutedInk,
      outline: GtColors.outlineInk,
      outlineVariant: GtColors.cardBorder,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: GtColors.offWhite,
      textTheme: baseTextTheme.copyWith(
        displayLarge: display(
          size: 44,
          weight: FontWeight.w700,
          height: 1.08,
          letterSpacing: -0.03,
        ),
        displayMedium: display(
          size: 34,
          weight: FontWeight.w700,
          height: 1.12,
          letterSpacing: -0.025,
        ),
        headlineLarge: display(
          size: 30,
          weight: FontWeight.w700,
          height: 1.15,
          letterSpacing: -0.02,
        ),
        headlineMedium: display(
          size: 24,
          weight: FontWeight.w700,
          height: 1.2,
          letterSpacing: -0.015,
        ),
        headlineSmall: display(
          size: 20,
          weight: FontWeight.w700,
          height: 1.25,
          letterSpacing: -0.01,
        ),
        titleLarge: display(size: 18, weight: FontWeight.w700, height: 1.3),
        titleMedium: body(size: 16, weight: FontWeight.w600),
        bodyLarge: body(size: 16, height: 1.5),
        bodyMedium: body(size: 14, height: 1.45),
        bodySmall: body(size: 12, color: GtColors.mutedInk),
        labelLarge: body(size: 14, weight: FontWeight.w600),
        labelMedium: body(size: 13, weight: FontWeight.w600),
        labelSmall: body(
          size: 11,
          weight: FontWeight.w700,
          color: GtColors.mutedInk,
          letterSpacing: 1.1,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: GtColors.offWhite,
        foregroundColor: GtColors.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: display(size: 22),
      ),
      cardTheme: CardThemeData(
        color: GtColors.surfaceWhite,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: GtColors.cardBorder),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: GtColors.surfaceWhite,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        hintStyle: body(size: 14, color: GtColors.mutedInk),
        errorStyle: body(
          size: 12,
          weight: FontWeight.w600,
          color: GtColors.supportingRed,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: GtColors.outlineInk, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: GtColors.burgundy, width: 1.8),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(
            color: GtColors.supportingRed,
            width: 1.8,
          ),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: GtColors.supportingRed, width: 2),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: GtColors.cardBorder, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: GtColors.burgundy,
          foregroundColor: GtColors.surfaceWhite,
          disabledBackgroundColor: GtColors.mutedBorder,
          disabledForegroundColor: GtColors.surfaceWhite,
          minimumSize: const Size(48, 52),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: body(size: 15, weight: FontWeight.w700),
          elevation: 0,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: GtColors.ink,
          minimumSize: const Size(48, 52),
          side: const BorderSide(color: GtColors.outlineInk, width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: body(size: 15, weight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: GtColors.burgundy,
          textStyle: body(size: 14, weight: FontWeight.w600),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: GtColors.softDivider,
        thickness: 1,
        space: 1,
      ),
    );
  }
}
