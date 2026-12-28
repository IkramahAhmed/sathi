import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import '../core/sky/sky.dart';
import '../core/theme/app_tokens.dart';
import '../core/widgets/sky_button.dart';
import '../core/theme/app_typography.dart';

abstract final class AppTheme {
  static ThemeData light() => _build(Brightness.light, AppTokens.light);
  static ThemeData dark() => _build(Brightness.dark, AppTokens.dark);

  /// The whole app in the colours of [sky].
  static ThemeData forSky(Sky sky, {required bool dark}) =>
      _build(dark ? Brightness.dark : Brightness.light, AppTokens.forSky(sky, dark: dark));

  static ThemeData _build(Brightness brightness, AppTokens t) {
    final isDark = brightness == Brightness.dark;
    // The seed fills in every Material colour; everything visible is replaced with
    // the app's own few colours so no stray tint shows up.
    final scheme = ColorScheme.fromSeed(seedColor: t.skyTop, brightness: brightness)
        .copyWith(
          primary: t.accent,
          onPrimary: t.onAccent,
          primaryContainer: Color.alphaBlend(t.accent.withValues(alpha: isDark ? 0.22 : 0.10), t.card),
          onPrimaryContainer: t.accent,
          secondaryContainer: Color.alphaBlend(t.accent.withValues(alpha: isDark ? 0.22 : 0.10), t.card),
          onSecondaryContainer: t.accent,
          tertiaryContainer: Color.alphaBlend(t.sun.withValues(alpha: isDark ? 0.18 : 0.20), t.card),
          onTertiaryContainer: t.label,
          error: t.negative,
          errorContainer: Color.alphaBlend(t.negative.withValues(alpha: isDark ? 0.20 : 0.08), t.card),
          onErrorContainer: t.negative,
          surface: t.groupedBackground,
          onSurface: t.label,
          onSurfaceVariant: t.secondaryLabel,
          surfaceContainerLowest: isDark ? t.groupedBackground : t.card,
          surfaceContainerLow: t.card,
          surfaceContainer: t.card,
          surfaceContainerHigh: t.card,
          surfaceContainerHighest: t.fill,
          outline: t.tertiaryLabel,
          outlineVariant: t.separator,
        );

    final text = AppTypography.textTheme(t.label, t.secondaryLabel);
    final cardShape = AppShape.card;

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      extensions: [t],
      scaffoldBackgroundColor: t.groupedBackground,
      fontFamily: AppTypography.family,
      textTheme: text,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      // iOS shows a soft press highlight instead of a ripple.
      splashFactory: NoSplash.splashFactory,
      highlightColor: t.separator.withValues(alpha: 0.35),
      hoverColor: Colors.transparent,
      // Android gets the iOS slide and the swipe-back gesture.
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: CupertinoPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        centerTitle: true,
        backgroundColor: t.groupedBackground,
        foregroundColor: t.label,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: text.titleMedium,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: t.card,
        surfaceTintColor: Colors.transparent,
        shape: cardShape,
        margin: EdgeInsets.zero,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: t.card,
        surfaceTintColor: Colors.transparent,
        shape: AppShape.rounded(Radii.sheet),
        titleTextStyle: text.titleMedium,
        contentTextStyle: text.bodyMedium,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: t.card,
        surfaceTintColor: Colors.transparent,
        shape: AppShape.sheet,
        clipBehavior: Clip.antiAlias,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? t.accent
              : t.tertiaryLabel.withValues(alpha: 0.45),
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: const CircleBorder(),
        side: BorderSide(color: t.tertiaryLabel, width: 1.8),
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? t.sun : Colors.transparent),
        checkColor: WidgetStatePropertyAll(t.onSun),
      ),
      // A chosen chip is solid; the others are plain cards.
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        side: BorderSide.none,
        color: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? t.accent : t.fill,
        ),
        showCheckmark: false,
        checkmarkColor: t.onAccent,
        deleteIconColor: t.secondaryLabel,
        iconTheme: IconThemeData(size: 18, color: t.accent),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        labelStyle: text.titleSmall?.copyWith(
          color: WidgetStateColor.resolveWith(
            (s) => s.contains(WidgetState.selected) ? t.onAccent : t.label,
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        // See-through: SkyFab paints the sky behind it.
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: const StadiumBorder(),
        extendedTextStyle: text.labelLarge,
      ),
      inputDecorationTheme: InputDecorationThemeData(
        hintStyle: text.bodyLarge?.copyWith(color: t.secondaryLabel),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: t.accent,
        linearTrackColor: t.fill,
        borderRadius: BorderRadius.circular(99),
      ),
      dividerTheme: DividerThemeData(color: t.separator, thickness: 1),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: AppShape.card,
        backgroundColor: isDark ? t.fill : t.label,
        contentTextStyle: text.bodyMedium?.copyWith(color: Colors.white),
        actionTextColor: const Color(0xFFFFDC8A),
      ),
      listTileTheme: ListTileThemeData(
        minVerticalPadding: 8,
        titleTextStyle: text.bodyLarge,
        subtitleTextStyle: text.bodyMedium?.copyWith(color: t.secondaryLabel),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 50),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          shape: const StadiumBorder(),
          textStyle: text.labelLarge,
          backgroundColor: t.buttonStart,
          foregroundColor: Colors.white,
          disabledBackgroundColor: t.fill,
          disabledForegroundColor: t.tertiaryLabel,
          backgroundBuilder: skyButtonBackground,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: const StadiumBorder(),
          textStyle: text.labelLarge,
          foregroundColor: t.label,
          side: BorderSide(color: t.separator),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: t.link, textStyle: text.labelLarge),
      ),
    );
  }
}
