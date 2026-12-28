import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../core/notifications/notification_channels.dart';
import '../../../core/notifications/notification_scheduler.dart';
import '../../../core/utils/tz_utils.dart';
import '../../../l10n/app_localizations.dart';
import '../../prayer/domain/entities/prayer_settings.dart';
import '../../prayer/domain/entities/prayer_times_day.dart';
import '../../prayer/domain/entities/prayer_window.dart';
import '../../prayer/presentation/l10n_helpers.dart';
import '../domain/class_plan.dart';

/// Where the plan is kept. The app's backup includes the preferences.
const classPlanKey = 'class_plan';

/// Marks the payload of these reminders, so a tap opens the right screen.
const classReminderKind = 'classes';

/// Id of the morning warning on [date]. Range 80000-80999.
int classReminderId(DateTime date) => 80000 + dayOfYear(date);

/// The warning for [day], one hour before the first class. Null when every
/// prayer has enough free time.
ScheduledAlarm? classReminderFor(
  SharedPreferences prefs,
  PrayerSettings settings,
  PrayerTimesDay day,
  PrayerTimesDay next,
) {
  final plan = ClassPlan.decode(prefs.getString(classPlanKey));
  final problems = planPrayers(
    date: day.date,
    windows: prayerWindows(day, next),
    timezoneId: settings.timezoneId,
    plan: plan,
  ).where((gap) => gap.isProblem).toList();
  if (problems.isEmpty) return null;

  final l10n = lookupAppLocalizations(localeFromTag(settings.localeTag));
  final date = day.date;
  final first = plan.classesOn(date.weekday).first.start;
  return ScheduledAlarm(
    id: classReminderId(date),
    at: tz.TZDateTime(tz.getLocation(settings.timezoneId), date.year, date.month, date.day, 0, first - 60),
    timezoneId: settings.timezoneId,
    title: l10n.classesWarnTitle,
    body: [
      for (final gap in problems)
        if (prayerLabel(l10n, gap.prayer, jumma: day.isFriday) case final name)
          gap.status == PrayerGapStatus.none ? l10n.classesWarnNone(name) : l10n.classesWarnShort(name, gap.minutes),
    ].join(' '),
    channelId: NotificationChannels.preReminder,
    payload: jsonEncode({'kind': classReminderKind}),
  );
}
