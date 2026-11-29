import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/app/theme.dart';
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

  test('both themes carry the tokens and the iOS type scale', () {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      expect(theme.extension<AppTokens>(), isNotNull);
      expect(theme.textTheme.headlineLarge?.fontSize, 34);
      expect(theme.textTheme.bodyLarge?.fontSize, 17);
      expect(theme.textTheme.bodySmall?.fontSize, 13);
    }
  });
}
