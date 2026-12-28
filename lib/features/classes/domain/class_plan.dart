import 'dart:convert';

import '../../../core/utils/tz_utils.dart';
import '../../prayer/domain/entities/prayer_name.dart';
import '../../prayer/domain/entities/prayer_window.dart';

/// A gap shorter than this is not worth offering, whatever the user needs.
const _shortestGap = 5;

/// One weekly class. Times are minutes after midnight on the wall clock.
class ClassSlot {
  const ClassSlot({
    required this.id,
    required this.name,
    required this.weekday,
    required this.start,
    required this.end,
  });

  final String id;
  final String name;

  /// 1 (Monday) to 7 (Sunday), as in [DateTime.weekday].
  final int weekday;
  final int start;
  final int end;

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'day': weekday, 'start': start, 'end': end};

  /// Null when the saved entry cannot be used.
  static ClassSlot? fromJson(Object? raw) => switch (raw) {
    {
      'id': final String id,
      'name': final String name,
      'day': final int day,
      'start': final int start,
      'end': final int end,
    }
        when day >= 1 && day <= 7 && start >= 0 && start < end && end <= 24 * 60 =>
      ClassSlot(id: id, name: name, weekday: day, start: start, end: end),
    _ => null,
  };
}

/// Everything the user entered on the Class + Prayer screen.
class ClassPlan {
  const ClassPlan({
    this.classes = const [],
    this.places = const [],
    this.needMinutes = 15,
    this.onHoliday = false,
  });

  /// Reads a saved plan. Anything unreadable is skipped, never thrown: the
  /// azan scheduler reads this too and must not fail because of it.
  factory ClassPlan.decode(String? saved) {
    if (saved == null) return const ClassPlan();
    try {
      final json = jsonDecode(saved) as Map<String, dynamic>;
      return ClassPlan(
        classes: [for (final raw in json['classes'] as List<dynamic>) ?ClassSlot.fromJson(raw)],
        places: (json['places'] as List<dynamic>).whereType<String>().toList(),
        needMinutes: json['need'] as int,
        onHoliday: json['holiday'] as bool,
      );
    } on Object {
      return const ClassPlan();
    }
  }

  final List<ClassSlot> classes;

  /// Where the user can pray on campus, in their own words.
  final List<String> places;

  /// Minutes one prayer takes, with wudu and the walk.
  final int needMinutes;

  /// College is closed: no planning and no warnings.
  final bool onHoliday;

  String encode() =>
      jsonEncode({'classes': classes, 'places': places, 'need': needMinutes, 'holiday': onHoliday});

  ClassPlan copyWith({List<ClassSlot>? classes, List<String>? places, int? needMinutes, bool? onHoliday}) =>
      ClassPlan(
        classes: classes ?? this.classes,
        places: places ?? this.places,
        needMinutes: needMinutes ?? this.needMinutes,
        onHoliday: onHoliday ?? this.onHoliday,
      );

  /// The classes on [weekday], earliest first.
  List<ClassSlot> classesOn(int weekday) =>
      classes.where((c) => c.weekday == weekday).toList()..sort((a, b) => a.start.compareTo(b.start));
}

enum PrayerGapStatus {
  /// There is enough free time.
  free,

  /// The longest free time is shorter than the user needs.
  short,

  /// Classes cover the whole prayer time.
  none,

  /// The prayer's time has ended.
  over,
}

/// When to pray one prayer on a class day. Times are minutes after midnight.
class PrayerGap {
  const PrayerGap(this.prayer, this.status, {this.start = 0, this.end = 0, this.nextClass});

  final PrayerName prayer;
  final PrayerGapStatus status;
  final int start;
  final int end;

  /// The class that ends the free time. Null when the prayer's time ends first.
  final ClassSlot? nextClass;

  int get minutes => end - start;
  bool get isProblem => status == PrayerGapStatus.short || status == PrayerGapStatus.none;
}

/// Finds the free time for each prayer that falls while the user is at college,
/// from the first class of [date] to the last.
///
/// [now] is minutes after midnight when [date] is today: time already gone is
/// not offered.
List<PrayerGap> planPrayers({
  required DateTime date,
  required List<PrayerWindow> windows,
  required String timezoneId,
  required ClassPlan plan,
  int now = 0,
}) {
  final classes = plan.classesOn(date.weekday);
  if (plan.onHoliday || classes.isEmpty) return const [];
  final firstStart = classes.first.start;
  final lastEnd = classes.map((c) => c.end).reduce((a, b) => a > b ? a : b);

  int minuteOf(DateTime instant, {bool roundUp = false}) {
    final at = toZoned(instant, timezoneId);
    final nextDay = DateTime(at.year, at.month, at.day).isAfter(dateOnly(date));
    return at.hour * 60 + at.minute + (nextDay ? 24 * 60 : 0) + (roundUp && at.second > 0 ? 1 : 0);
  }

  return [
    for (final window in windows)
      if ((minuteOf(window.start, roundUp: true), minuteOf(window.end)) case (final start, final end)
          when start < lastEnd && end > firstStart)
        _gapFor(window.prayer, start, end, classes, plan.needMinutes, now),
  ];
}

PrayerGap _gapFor(PrayerName prayer, int start, int end, List<ClassSlot> classes, int need, int now) {
  if (end <= now) return PrayerGap(prayer, PrayerGapStatus.over);

  PrayerGap? longest;
  var from = start > now ? start : now;
  for (final next in [...classes, null]) {
    final until = next == null || next.start > end ? end : next.start;
    final gap = PrayerGap(
      prayer,
      until - from >= need ? PrayerGapStatus.free : PrayerGapStatus.short,
      start: from,
      end: until,
      nextClass: until == next?.start ? next : null,
    );
    if (gap.status == PrayerGapStatus.free) return gap;
    if (gap.minutes >= _shortestGap && gap.minutes > (longest?.minutes ?? 0)) longest = gap;
    if (next != null && next.end > from) from = next.end;
  }
  return longest ?? PrayerGap(prayer, PrayerGapStatus.none);
}
