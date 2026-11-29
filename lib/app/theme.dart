import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import '../core/theme/app_tokens.dart';
import '../core/theme/app_typography.dart';

abstract final class AppTheme {
  static const Color seed = Color(0xFF0B6E4F);

  /// Warm gold — used only for the "next prayer" time and countdown progress bar.
  static const Color gold = Color(0xFFC8952A);

  /// A paler gold for text on the green countdown card (the plain gold is too faint there).
  static const Color goldOnGreen = Color(0xFFFFE08A);

  static ThemeData light() => _build(Brightness.light, AppTokens.light);
  static ThemeData dark() => _build(Brightness.dark, AppTokens.dark);

  static ThemeData _build(Brightness brightness, AppTokens t) {
    final isDark = brightness == Brightness.dark;
    // The seed gives the full set of green shades; the greys are replaced with
    // iOS greys so pages, cards and text read like an iPhone app.
    final scheme = ColorScheme.fromSeed(seedColor: seed, brightness: brightness)
        .copyWith(
          primary: t.accent,
          onPrimary: isDark ? const Color(0xFF00251A) : Colors.white,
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
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: t.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: kTabBarHeight - 0.5,
        indicatorColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            size: 25,
            color: s.contains(WidgetState.selected)
                ? t.accent
                : t.tertiaryLabel,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: s.contains(WidgetState.selected)
                ? t.accent
                : t.secondaryLabel,
          ),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? t.accent
              : (isDark ? const Color(0xFF48484A) : const Color(0xFFD1D1D6)),
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: const CircleBorder(),
        side: BorderSide(color: t.tertiaryLabel, width: 1.5),
      ),
      chipTheme: ChipThemeData(
        shape: AppShape.chip,
        side: BorderSide.none,
        backgroundColor: t.fill,
        labelStyle: text.bodyMedium,
      ),
      dividerTheme: DividerThemeData(color: t.separator, thickness: 0.5),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: AppShape.card,
        backgroundColor: isDark ? t.fill : const Color(0xFF2C2C2E),
        contentTextStyle: text.bodyMedium?.copyWith(color: Colors.white),
        actionTextColor: isDark ? t.accent : const Color(0xFF7FE0B8),
      ),
      listTileTheme: ListTileThemeData(
        minVerticalPadding: 8,
        titleTextStyle: text.bodyLarge,
        subtitleTextStyle: text.bodyMedium?.copyWith(color: t.secondaryLabel),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: AppShape.button,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: AppShape.button,
          side: BorderSide(color: t.separator),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
    );
  }
}
