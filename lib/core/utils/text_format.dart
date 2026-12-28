import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show NumberFormat;

/// The `intl` date locale for the language the app is showing. Roman Urdu uses
/// English date symbols, so only real Urdu switches.
String dateLocaleOf(BuildContext context) => Localizations.localeOf(context).languageCode == 'ur' ? 'ur' : 'en';

/// 12-hour time such as `5:41 AM`.
///
/// Urdu's date data spells the marker as a bare "a" or "p", which is easy to misread,
/// so the marker is added here instead of taken from `intl`.
String formatTime12(DateTime t) {
  final hour = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final minute = t.minute.toString().padLeft(2, '0');
  return '$hour:$minute ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// Keeps [text] reading left to right inside right-to-left text.
///
/// Without it a sign in front of an amount ("+ Rs 1,500") ends up after the number
/// in Urdu ("Rs 1,500 +"). The isolate marks leave the surrounding text alone.
String keepLtr(String text) => '\u2066$text\u2069';

/// The first word of [name], to fit under a small picture.
String firstWord(String name) => name.trim().split(RegExp(r'\s+')).first;

/// `950`, `1,200` or `12.5k`: short enough to stand under a small picture.
String shortNumber(double value) => value < 10000
    ? NumberFormat('#,##0', 'en').format(value)
    : NumberFormat.compact(locale: 'en').format(value);

/// "5:54 AM" without the AM, for a row of times that already run in order.
String withoutAmPm(String clock) => clock.replaceAll(RegExp(r'\s*(AM|PM)'), '');
