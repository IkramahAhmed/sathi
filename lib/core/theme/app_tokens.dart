import 'package:flutter/material.dart';

/// Height of the bottom tab bar: its 64 plus the hairline on top.
const double kTabBarHeight = 64.5;

/// Spacing on a 4/8-point grid. Screen side padding is [l] to [xl].
abstract final class Space {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 12;
  static const double l = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
}

/// Corner radii. Use [AppShape] to get the continuous iOS corner.
abstract final class Radii {
  static const double chip = 10;
  static const double button = 12;
  static const double card = 14;
  static const double sheet = 16;
}

/// iOS-style continuous ("squircle") corners.
abstract final class AppShape {
  static RoundedSuperellipseBorder rounded(
    double radius, {
    BorderSide side = BorderSide.none,
  }) => RoundedSuperellipseBorder(
    borderRadius: BorderRadius.circular(radius),
    side: side,
  );

  static RoundedSuperellipseBorder get card => rounded(Radii.card);
  static RoundedSuperellipseBorder get button => rounded(Radii.button);
  static RoundedSuperellipseBorder get chip => rounded(Radii.chip);

  static RoundedSuperellipseBorder get sheet => const RoundedSuperellipseBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
  );
}

/// The app's design tokens, read through [AppTokens.of]. Screens use these
/// instead of hardcoded colors.
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.groupedBackground,
    required this.card,
    required this.fill,
    required this.thumb,
    required this.separator,
    required this.label,
    required this.secondaryLabel,
    required this.tertiaryLabel,
    required this.accent,
    required this.positive,
    required this.negative,
    required this.prayerTint,
    required this.moneyTint,
    required this.udhaarTint,
    required this.tasksTint,
    required this.rozaTint,
    required this.reviewTint,
    required this.vaultTint,
  });

  /// Page background (iOS "grouped background").
  final Color groupedBackground;

  /// Cards and grouped lists sitting on the page background.
  final Color card;

  /// Quiet fill for icon tiles, chips and progress tracks.
  final Color fill;

  /// The moving highlight of a sliding segmented control.
  final Color thumb;

  /// Hairlines between rows.
  final Color separator;

  final Color label;

  /// For supporting text. Passes 4.5:1 on both the page and the cards.
  final Color secondaryLabel;

  /// For hints and decoration only, not for text that must be read.
  final Color tertiaryLabel;

  final Color accent;
  final Color positive;
  final Color negative;

  /// Soft icon tint per module, like the icons in iOS Settings. White icons sit on
  /// these, so they are the same in light and dark mode.
  final Color prayerTint;
  final Color moneyTint;
  final Color udhaarTint;
  final Color tasksTint;
  final Color rozaTint;
  final Color reviewTint;
  final Color vaultTint;

  static const AppTokens light = AppTokens(
    groupedBackground: Color(0xFFF2F2F7),
    card: Color(0xFFFFFFFF),
    fill: Color(0xFFE5E5EA),
    thumb: Color(0xFFFFFFFF),
    separator: Color(0xFFC6C6C8),
    label: Color(0xFF1C1C1E),
    secondaryLabel: Color(0xFF636366),
    tertiaryLabel: Color(0xFF8E8E93),
    accent: Color(0xFF0B6E4F),
    positive: Color(0xFF1B7F3B),
    negative: Color(0xFFC62828),
    prayerTint: Color(0xFF2E9E6B),
    moneyTint: Color(0xFFC77400),
    udhaarTint: Color(0xFF2F6FDE),
    tasksTint: Color(0xFF7B55D6),
    rozaTint: Color(0xFF4B4FC4),
    reviewTint: Color(0xFFD6457A),
    vaultTint: Color(0xFF6E6E73),
  );

  /// Dark mode uses iOS greys, not pure black.
  static const AppTokens dark = AppTokens(
    groupedBackground: Color(0xFF1C1C1E),
    card: Color(0xFF2C2C2E),
    fill: Color(0xFF3A3A3C),
    thumb: Color(0xFF636366),
    separator: Color(0xFF48484A),
    label: Color(0xFFFFFFFF),
    secondaryLabel: Color(0xFFAEAEB2),
    tertiaryLabel: Color(0xFF8E8E93),
    accent: Color(0xFF5CCB9E),
    positive: Color(0xFF5FD38A),
    negative: Color(0xFFFF8A80),
    prayerTint: Color(0xFF2E9E6B),
    moneyTint: Color(0xFFC77400),
    udhaarTint: Color(0xFF2F6FDE),
    tasksTint: Color(0xFF7B55D6),
    rozaTint: Color(0xFF4B4FC4),
    reviewTint: Color(0xFFD6457A),
    vaultTint: Color(0xFF6E6E73),
  );

  static AppTokens of(BuildContext context) =>
      Theme.of(context).extension<AppTokens>() ?? light;

  @override
  AppTokens copyWith({
    Color? groupedBackground,
    Color? card,
    Color? fill,
    Color? thumb,
    Color? separator,
    Color? label,
    Color? secondaryLabel,
    Color? tertiaryLabel,
    Color? accent,
    Color? positive,
    Color? negative,
    Color? prayerTint,
    Color? moneyTint,
    Color? udhaarTint,
    Color? tasksTint,
    Color? rozaTint,
    Color? reviewTint,
    Color? vaultTint,
  }) => AppTokens(
    groupedBackground: groupedBackground ?? this.groupedBackground,
    card: card ?? this.card,
    fill: fill ?? this.fill,
    thumb: thumb ?? this.thumb,
    separator: separator ?? this.separator,
    label: label ?? this.label,
    secondaryLabel: secondaryLabel ?? this.secondaryLabel,
    tertiaryLabel: tertiaryLabel ?? this.tertiaryLabel,
    accent: accent ?? this.accent,
    positive: positive ?? this.positive,
    negative: negative ?? this.negative,
    prayerTint: prayerTint ?? this.prayerTint,
    moneyTint: moneyTint ?? this.moneyTint,
    udhaarTint: udhaarTint ?? this.udhaarTint,
    tasksTint: tasksTint ?? this.tasksTint,
    rozaTint: rozaTint ?? this.rozaTint,
    reviewTint: reviewTint ?? this.reviewTint,
    vaultTint: vaultTint ?? this.vaultTint,
  );

  @override
  AppTokens lerp(AppTokens? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppTokens(
      groupedBackground: mix(groupedBackground, other.groupedBackground),
      card: mix(card, other.card),
      fill: mix(fill, other.fill),
      thumb: mix(thumb, other.thumb),
      separator: mix(separator, other.separator),
      label: mix(label, other.label),
      secondaryLabel: mix(secondaryLabel, other.secondaryLabel),
      tertiaryLabel: mix(tertiaryLabel, other.tertiaryLabel),
      accent: mix(accent, other.accent),
      positive: mix(positive, other.positive),
      negative: mix(negative, other.negative),
      prayerTint: mix(prayerTint, other.prayerTint),
      moneyTint: mix(moneyTint, other.moneyTint),
      udhaarTint: mix(udhaarTint, other.udhaarTint),
      tasksTint: mix(tasksTint, other.tasksTint),
      rozaTint: mix(rozaTint, other.rozaTint),
      reviewTint: mix(reviewTint, other.reviewTint),
      vaultTint: mix(vaultTint, other.vaultTint),
    );
  }
}
