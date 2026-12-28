import 'package:flutter/material.dart';

/// The iOS text styles, mapped onto Material's text roles so every existing
/// widget picks them up. The font is Figtree: round and even, like the line in the
/// sky. It has no Urdu letters, so Urdu keeps Android's own Urdu font.
///
///   Large Title 34 bold    -> headlineLarge / displayLarge
///   Title 1 28 bold        -> headlineMedium / displayMedium
///   Title 2 22 bold        -> headlineSmall / displaySmall
///   Title 3 20 semibold    -> titleLarge
///   Headline 17 semibold   -> titleMedium
///   Body 17                -> bodyLarge
///   Callout 16 semibold    -> labelLarge (buttons)
///   Subheadline 15         -> bodyMedium, titleSmall (semibold)
///   Footnote 13            -> bodySmall, labelMedium
///   Caption 12             -> labelSmall
abstract final class AppTypography {
  static const String family = 'Figtree';

  /// For paragraphs, where digits read better at their natural width.
  static const List<FontFeature> reading = [FontFeature.proportionalFigures()];

  static TextStyle _s(
    double size,
    double line,
    FontWeight weight,
    Color color,
  ) => TextStyle(
    fontFamily: family,
    // Every digit has the same width, so amounts and times stand in straight columns.
    fontFeatures: const [FontFeature.tabularFigures()],
    fontSize: size,
    height: line / size,
    fontWeight: weight,
    // Big text is set tighter; Material's own wide spacing is switched off.
    letterSpacing: size >= 28 ? -0.6 : size >= 20 ? -0.2 : 0,
    color: color,
  );

  static TextTheme textTheme(Color label, Color secondary) {
    final largeTitle = _s(34, 41, FontWeight.w700, label);
    final title1 = _s(28, 34, FontWeight.w700, label);
    final title2 = _s(22, 28, FontWeight.w700, label);
    return TextTheme(
      displayLarge: largeTitle,
      displayMedium: title1,
      displaySmall: title2,
      headlineLarge: largeTitle,
      headlineMedium: title1,
      headlineSmall: title2,
      titleLarge: _s(20, 25, FontWeight.w600, label),
      titleMedium: _s(17, 22, FontWeight.w600, label),
      titleSmall: _s(15, 20, FontWeight.w600, label),
      bodyLarge: _s(17, 22, FontWeight.w400, label),
      bodyMedium: _s(15, 20, FontWeight.w400, label),
      bodySmall: _s(13, 18, FontWeight.w400, secondary),
      labelLarge: _s(16, 21, FontWeight.w600, label),
      labelMedium: _s(13, 18, FontWeight.w500, secondary),
      labelSmall: _s(12, 16, FontWeight.w500, secondary),
    );
  }
}
