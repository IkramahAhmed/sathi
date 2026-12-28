import 'dart:convert';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import 'local_notification_scheduler.dart';
import 'notification_channels.dart';

/// Notifications that come every morning, even when the app is not opened. Each one is
/// on until the user turns it off. The ids are above the prayer range, so rescheduling
/// prayers never cancels them.
enum MorningReminder {
  /// The server's new list is ready by 6:40 Pakistan time.
  news(150001, NotificationChannels.morningNews, 7 * 60 + 30),
  term(150002, NotificationChannels.dailyTerm, 8 * 60),
  devopsTerm(150003, NotificationChannels.dailyTerm, 8 * 60 + 30);

  const MorningReminder(this.id, this.channel, this.defaultMinutes);

  final int id;
  final String channel;
  final int defaultMinutes;

  String get _onKey => '${name}_reminder_on';
  String get _minutesKey => '${name}_reminder_minutes';

  ReminderTime load(SharedPreferences prefs) => (
    enabled: prefs.getBool(_onKey) ?? true,
    minutes: (prefs.getInt(_minutesKey) ?? defaultMinutes).clamp(0, 24 * 60 - 1),
  );

  Future<void> save(SharedPreferences prefs, ReminderTime time) async {
    await prefs.setBool(_onKey, time.enabled);
    await prefs.setInt(_minutesKey, time.minutes);
  }

  /// The reminder a tapped notification belongs to, or null when it is another one.
  static MorningReminder? fromPayload(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final json = jsonDecode(payload);
      return json is Map ? values.where((r) => r.name == json['morning']).firstOrNull : null;
    } on FormatException {
      return null;
    }
  }
}

/// [minutes] is counted from midnight.
typedef ReminderTime = ({bool enabled, int minutes});

typedef ReminderText = ({String title, String body});

/// Null [text] means there is nothing to say, so the reminder is cancelled.
typedef ApplyMorningReminder = Future<void> Function(
  SharedPreferences prefs,
  MorningReminder reminder,
  ReminderText? text, {
  bool onlyIfChanged,
});

/// The next time after [now] that is [minutes] after midnight.
DateTime nextDailyOccurrence(DateTime now, int minutes) {
  final today = DateTime(now.year, now.month, now.day, 0, minutes);
  return today.isAfter(now) ? today : DateTime(now.year, now.month, now.day + 1, 0, minutes);
}

/// Schedules [reminder] from its saved settings, or cancels it when it is off.
///
/// With [onlyIfChanged] a waiting one with the same text is left alone, so opening the
/// app just after the due time cannot cancel one Android is about to deliver a little late.
Future<void> applyMorningReminder(
  SharedPreferences prefs,
  MorningReminder reminder,
  ReminderText? text, {
  bool onlyIfChanged = false,
}) async {
  final plugin = FlutterLocalNotificationsPlugin();
  await LocalNotificationScheduler.initialize(plugin);
  final (:enabled, :minutes) = reminder.load(prefs);

  // Android may hold an inexact one back for up to an hour to save battery.
  final exact =
      await plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.canScheduleExactNotifications() ??
      false;
  // The mode is part of the payload, so a waiting one set in the other mode is replaced.
  final payload = jsonEncode({'morning': reminder.name, 'exact': exact});

  if (onlyIfChanged && enabled && text != null) {
    final pending = await plugin.pendingNotificationRequests();
    final waiting = pending.where((p) => p.id == reminder.id).firstOrNull;
    if (waiting != null && (waiting.title, waiting.body, waiting.payload) == (text.title, text.body, payload)) return;
  }
  await plugin.cancel(id: reminder.id);
  if (!enabled || text == null) return;

  await plugin.zonedSchedule(
    id: reminder.id,
    scheduledDate: tz.TZDateTime.from(nextDailyOccurrence(DateTime.now(), minutes), tz.local),
    notificationDetails: NotificationChannels.detailsFor(reminder.channel, fullText: text.body),
    androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
    title: text.title,
    body: text.body,
    payload: payload,
    matchDateTimeComponents: DateTimeComponents.time,
  );
}
