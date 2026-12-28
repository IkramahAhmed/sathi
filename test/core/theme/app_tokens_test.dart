import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/app/theme.dart';
import 'package:saathi/core/sky/sky.dart';
import 'package:saathi/core/theme/app_tokens.dart';

double _lum(Color c) {
  double ch(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double contrast(Color a, Color b) {
  final x = _lum(a);
  final y = _lum(b);
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  for (final entry in {'light': AppTokens.light, 'dark': AppTokens.dark}.entries) {
    final t = entry.value;
    group('${entry.key} text contrast (WCAG AA 4.5:1)', () {
      for (final bg in {'page': t.groupedBackground, 'card': t.card, 'fill': t.fill}.entries) {
        test('label on ${bg.key}', () => expect(contrast(t.label, bg.value), greaterThanOrEqualTo(4.5)));
        test('secondary label on ${bg.key}', () => expect(contrast(t.secondaryLabel, bg.value), greaterThanOrEqualTo(4.5)));
      }
      test('accent on page and card', () {
        expect(contrast(t.accent, t.groupedBackground), greaterThanOrEqualTo(4.5));
        expect(contrast(t.accent, t.card), greaterThanOrEqualTo(4.5));
      });
      test('positive and negative on the card', () {
        expect(contrast(t.positive, t.card), greaterThanOrEqualTo(4.5));
        expect(contrast(t.negative, t.card), greaterThanOrEqualTo(4.5));
      });
    });
  }

  test('text can be read at every minute of the day, on white and on dark pages', () {
    for (var m = 0.0; m < 1440; m += 5) {
      final sky = Sky.at(m, fajr: 350, sunrise: 430, dhuhr: 750, asr: 970, maghrib: 1070, isha: 1150);
      for (final dark in [false, true]) {
        final t = AppTokens.forSky(sky, dark: dark);
        final why = 'minute $m, dark $dark';
        for (final bg in [t.groupedBackground, t.card, t.fill]) {
          expect(contrast(t.label, bg), greaterThanOrEqualTo(4.5), reason: why);
          expect(contrast(t.secondaryLabel, bg), greaterThanOrEqualTo(4.5), reason: why);
          expect(contrast(t.accent, bg), greaterThanOrEqualTo(4.5), reason: why);
        }
        for (final bg in [t.skyTop, t.skyBottom, t.buttonStart, t.buttonEnd]) {
          expect(contrast(Colors.white, bg), greaterThanOrEqualTo(4.5), reason: why);
        }
        for (final small in [t.skySoft, t.skyGold]) {
          expect(contrast(small, t.skyTop), greaterThanOrEqualTo(4.5), reason: why);
          expect(contrast(small, t.skyBottom), greaterThanOrEqualTo(4.5), reason: why);
        }
        expect(contrast(t.link, t.groupedBackground), greaterThanOrEqualTo(4.5), reason: why);
        expect(contrast(t.link, t.card), greaterThanOrEqualTo(4.5), reason: why);
        expect(contrast(t.onAccent, t.accent), greaterThanOrEqualTo(4.5), reason: why);
        expect(contrast(t.onSun, t.sun), greaterThanOrEqualTo(4.5), reason: why);
      }
    }
  });

  test('every text style uses the app font and digits of one width', () {
    final text = AppTheme.light().textTheme;
    for (final s in [text.headlineLarge, text.titleMedium, text.bodyLarge, text.bodyMedium, text.bodySmall, text.labelLarge]) {
      expect(s?.fontFamily, 'Figtree');
      expect(s?.fontFeatures, contains(const FontFeature.tabularFigures()));
    }
  });

  test('both themes carry the tokens and the iOS type scale', () {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      expect(theme.extension<AppTokens>(), isNotNull);
      expect(theme.textTheme.headlineLarge?.fontSize, 34);
      expect(theme.textTheme.bodyLarge?.fontSize, 17);
      expect(theme.textTheme.bodySmall?.fontSize, 13);
    }
  });
}
