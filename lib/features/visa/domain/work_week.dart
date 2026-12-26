/// One shift, counted on the day it starts.
class Shift {
  const Shift({required this.id, required this.date, required this.job, required this.minutes, this.centsPerHour});

  final String id;
  final DateTime date;
  final String job;
  final int minutes;
  final int? centsPerHour;

  Map<String, Object?> toJson() => {
    'id': id,
    'date': dayKey(date),
    'job': job,
    'minutes': minutes,
    'centsPerHour': centsPerHour,
  };

  /// Null when a saved entry cannot be read.
  static Shift? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], date = json['date'], job = json['job'], minutes = json['minutes'];
    final day = date is String ? DateTime.tryParse(date) : null;
    if (id is! String || day == null || job is! String || minutes is! int) return null;
    final rate = json['centsPerHour'];
    return Shift(id: id, date: day, job: job, minutes: minutes, centsPerHour: rate is int ? rate : null);
  }
}

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// The days when a Stamp 2 student may work 40 hours a week:
/// June to September, and 15 December to 15 January.
bool isWorkHoliday(DateTime d) =>
    (d.month >= 6 && d.month <= 9) || (d.month == 12 && d.day >= 15) || (d.month == 1 && d.day <= 15);

/// A Monday to Sunday week and the shifts in it. All jobs count together.
class WorkWeek {
  WorkWeek(DateTime day, Iterable<Shift> all) : start = DateTime(day.year, day.month, day.day - day.weekday + 1) {
    final keys = {for (final d in days) dayKey(d)};
    shifts = [
      for (final s in all)
        if (keys.contains(dayKey(s.date))) s,
    ]..sort((a, b) => a.date.compareTo(b.date));
  }

  final DateTime start;
  late final List<Shift> shifts;

  List<DateTime> get days => [for (var i = 0; i < 7; i++) DateTime(start.year, start.month, start.day + i)];

  /// A week that is only partly in the holidays gets the lower limit, to stay safe.
  int get limitMinutes => (days.every(isWorkHoliday) ? 40 : 20) * 60;

  int get usedMinutes => shifts.fold(0, (sum, s) => sum + s.minutes);
  int get leftMinutes => limitMinutes - usedMinutes;

  /// Expected pay before tax, for the shifts that have an hourly rate.
  int get payCents => shifts.fold(0, (sum, s) => sum + ((s.centsPerHour ?? 0) * s.minutes / 60).round());
}

/// Reads "7.5" or "7,5". Null when it is not a number above zero.
double? parseAmount(String text) {
  final value = double.tryParse(text.trim().replaceAll(',', '.'));
  return value != null && value.isFinite && value > 0 ? value : null;
}

/// 450 minutes is "7.5", 1200 is "20".
String hoursText(int minutes) => (minutes / 60).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
