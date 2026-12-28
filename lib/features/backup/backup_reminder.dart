import 'dart:convert';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../core/notifications/local_notification_scheduler.dart';
import '../../core/notifications/notification_channels.dart';
import '../../l10n/app_localizations.dart';
import '../review/data/weekly_review_scheduler.dart' show nextWeeklyOccurrence;

/// Above the prayer range, so rescheduling prayers never cancels it.
const int kBackupReminderNotifId = 150010;

const _type = 'backup_reminder';
const _onKey = 'backup_reminder_on';

bool isBackupReminderPayload(String? payload) {
  if (payload == null || payload.isEmpty) return false;
  try {
    final json = jsonDecode(payload);
    return json is Map && json['type'] == _type;
  } on FormatException {
    return false;
  }
}

bool backupReminderOn(SharedPreferences prefs) => prefs.getBool(_onKey) ?? true;

typedef ApplyBackupReminder = Future<void> Function(SharedPreferences prefs, AppLocalizations l10n);

/// Replaced in tests, where there is no notification plugin.
final applyBackupReminderProvider = Provider<ApplyBackupReminder>((_) => applyBackupReminder);

Future<void> setBackupReminder(SharedPreferences prefs, {required bool on}) => prefs.setBool(_onKey, on);

/// Every Sunday at 20:00: save a copy outside this phone. The automatic backups are inside
/// the app, so they are lost together with the phone. Leaves one that is already waiting
/// alone, and cancels it when the reminder is off.
Future<void> applyBackupReminder(SharedPreferences prefs, AppLocalizations l10n) async {
  final plugin = FlutterLocalNotificationsPlugin();
  await LocalNotificationScheduler.initialize(plugin);
  if (!backupReminderOn(prefs)) return plugin.cancel(id: kBackupReminderNotifId);

  final pending = await plugin.pendingNotificationRequests();
  if (pending.any((p) => p.id == kBackupReminderNotifId && p.body == l10n.backupReminderBody)) return;
  await plugin.zonedSchedule(
    id: kBackupReminderNotifId,
    scheduledDate: tz.TZDateTime.from(nextWeeklyOccurrence(DateTime.now(), DateTime.sunday, 20 * 60), tz.local),
    notificationDetails: NotificationChannels.detailsFor(
      NotificationChannels.backupReminder,
      fullText: l10n.backupReminderBody,
    ),
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    title: l10n.todayBackupTitle,
    body: l10n.backupReminderBody,
    payload: jsonEncode({'type': _type}),
    matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
  );
}
