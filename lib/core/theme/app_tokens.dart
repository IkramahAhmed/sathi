import 'package:flutter/material.dart';

import '../sky/sky.dart';

/// Height of the floating tab bar itself.
const double kTabBarBody = 66;

/// Space the floating tab bar takes at the bottom of a page, with its margins.
const double kTabBarHeight = kTabBarBody + 16;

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
  static const double chip = 14;
  static const double button = 16;
  static const double card = 22;
  static const double sheet = 28;

  /// The one big card at the top of a page.
  static const double hero = 28;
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
  static RoundedSuperellipseBorder get hero => rounded(Radii.hero);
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
    required this.onAccent,
    required this.link,
    required this.buttonStart,
    required this.buttonEnd,
    required this.skyTop,
    required this.skyBottom,
    required this.skySoft,
    required this.skyGold,
    required this.night,
    required this.sun,
    required this.onSun,
    required this.positive,
    required this.negative,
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

  /// Selected states, links and small buttons: a colour of the sky above the page.
  final Color accent;

  /// Text and icons on a plain [accent] background.
  final Color onAccent;

  /// Text that opens something. At night it is soft gold, like a lamp.
  final Color link;

  /// Main buttons are a small piece of the sky on the same screen: these two colours
  /// from left to right, always with white text.
  final Color buttonStart;
  final Color buttonEnd;

  /// The sky at the top of every page. Always dark enough for white text.
  final Color skyTop;
  final Color skyBottom;

  /// Small words in the sky: softer than the white number beside them.
  final Color skySoft;

  /// The name under a shape that is done.
  final Color skyGold;

  /// 0 by day and 1 at night. Stars show when it is dark.
  final double night;

  /// Gold: something is done.
  final Color sun;

  /// Text and icons on [sun].
  final Color onSun;
  final Color positive;
  final Color negative;

  /// The button's sky colours as a gradient.
  Gradient get button => LinearGradient(
    begin: const Alignment(-1, -0.5),
    end: const Alignment(1, 0.5),
    colors: [buttonStart, buttonEnd],
    stops: const [0.1, 0.95],
  );

  /// Builds all colours from the sky, so no screen has a colour its sky does not have.
  factory AppTokens.forSky(Sky sky, {required bool dark}) {
    Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
    const white = Color(0xFFFFFFFF);
    const black = Color(0xFF000000);
    const lamp = Color(0xFFFFD98E);
    // Lightened only as far as this sky needs for easy reading.
    final skySoft = _readable(mix(sky.bottom, white, 0.86), sky.bottom);
    final skyGold = _readable(lamp, sky.bottom);
    if (dark) {
      const page = Color(0xFF0C0F1C);
      return AppTokens(
        groupedBackground: page,
        card: mix(page, sky.bottom, 0.26),
        fill: mix(page, sky.bottom, 0.42),
        thumb: mix(const Color(0xFF3A4468), sky.bottom, 0.3),
        separator: const Color(0xFF262C46),
        label: const Color(0xFFF6F1E6),
        secondaryLabel: const Color(0xFFB2B4C4),
        tertiaryLabel: const Color(0xFF7D859C),
        accent: mix(sky.bottom, const Color(0xFFC6D2FF), 0.92),
        onAccent: const Color(0xFF0B1026),
        link: lamp,
        buttonStart: mix(sky.top, const Color(0xFF4B5CC4), 0.72),
        buttonEnd: mix(sky.bottom, const Color(0xFF6F62C9), 0.62),
        skyTop: sky.top,
        skyBottom: sky.bottom,
        skySoft: skySoft,
        skyGold: skyGold,
        night: sky.night,
        sun: const Color(0xFFF5B942),
        onSun: const Color(0xFF2A1C00),
        positive: const Color(0xFF7FD8A8),
        negative: const Color(0xFFFF9A8C),
      );
    }
    return AppTokens(
      groupedBackground: const Color(0xFFFFFFFF),
      card: mix(const Color(0xFFFFFFFF), sky.bottom, 0.06),
      fill: mix(const Color(0xFFFFFFFF), sky.bottom, 0.11),
      thumb: const Color(0xFFFFFFFF),
      separator: const Color(0xFFE4E8F0),
      // The sky's own colour, made as dark as ink.
      label: mix(sky.top, black, 0.52),
      secondaryLabel: mix(mix(sky.top, const Color(0xFF6E707D), 0.62), black, 0.12),
      tertiaryLabel: const Color(0xFF868DA0),
      accent: sky.top,
      onAccent: const Color(0xFFFFFFFF),
      link: sky.top,
      buttonStart: sky.top,
      buttonEnd: sky.bottom,
      skyTop: sky.top,
      skyBottom: sky.bottom,
      skySoft: skySoft,
      skyGold: skyGold,
      night: sky.night,
      sun: const Color(0xFFF5B942),
      onSun: const Color(0xFF2A1C00),
      positive: const Color(0xFF1B6E47),
      negative: const Color(0xFFB23A2E),
    );
  }

  /// [color] made lighter until small text in it is easy to read on [background] (4.6:1).
  static Color _readable(Color color, Color background) {
    var c = color;
    for (var i = 0; i < 40 && (c.computeLuminance() + 0.05) / (background.computeLuminance() + 0.05) < 4.6; i++) {
      c = Color.lerp(c, const Color(0xFFFFFFFF), 0.06)!;
    }
    return c;
  }

  static final AppTokens light = AppTokens.forSky(Sky.noon, dark: false);
  static final AppTokens dark = AppTokens.forSky(Sky.midnight, dark: true);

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
    Color? onAccent,
    Color? link,
    Color? buttonStart,
    Color? buttonEnd,
    Color? skyTop,
    Color? skyBottom,
    Color? skySoft,
    Color? skyGold,
    double? night,
    Color? sun,
    Color? onSun,
    Color? positive,
    Color? negative,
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
    onAccent: onAccent ?? this.onAccent,
    link: link ?? this.link,
    buttonStart: buttonStart ?? this.buttonStart,
    buttonEnd: buttonEnd ?? this.buttonEnd,
    skyTop: skyTop ?? this.skyTop,
    skyBottom: skyBottom ?? this.skyBottom,
    skySoft: skySoft ?? this.skySoft,
    skyGold: skyGold ?? this.skyGold,
    night: night ?? this.night,
    sun: sun ?? this.sun,
    onSun: onSun ?? this.onSun,
    positive: positive ?? this.positive,
    negative: negative ?? this.negative,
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
      onAccent: mix(onAccent, other.onAccent),
      link: mix(link, other.link),
      buttonStart: mix(buttonStart, other.buttonStart),
      buttonEnd: mix(buttonEnd, other.buttonEnd),
      skyTop: mix(skyTop, other.skyTop),
      skyBottom: mix(skyBottom, other.skyBottom),
      skySoft: mix(skySoft, other.skySoft),
      skyGold: mix(skyGold, other.skyGold),
      night: night + (other.night - night) * t,
      sun: mix(sun, other.sun),
      onSun: mix(onSun, other.onSun),
      positive: mix(positive, other.positive),
      negative: mix(negative, other.negative),
    );
  }
}
