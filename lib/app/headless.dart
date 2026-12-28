import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/native/method_channel_bridge.dart';
import '../core/notifications/local_notification_scheduler.dart';
import '../core/storage/app_database.dart';
import '../core/sync/sync_config.dart';
import '../core/utils/clock.dart';
import '../core/utils/logger.dart';
import '../core/utils/result.dart';
import '../core/services/notification_listener_provider.dart' show drainCaptureQueue;
import '../core/utils/timezone_setup.dart';
import '../features/classes/data/class_reminders.dart';
import '../features/news/data/news_store.dart';
import '../features/news/data/offline_news.dart';
import '../features/news/domain/news_marks.dart';
import '../features/prayer/data/datasources/adhan_calculator.dart';
import '../features/tasks/data/task_reminders.dart';
import '../features/prayer/data/datasources/settings_local_data_source.dart';
import '../features/prayer/data/reminders/drift_reminder_state.dart';
import '../features/prayer/data/reminders/reminder_mute_store.dart';
import '../features/prayer/data/repositories/prayer_repository_impl.dart';
import '../features/prayer/data/repositories/settings_repository_impl.dart';
import '../features/prayer/domain/entities/prayer_name.dart';
import '../features/prayer/domain/usecases/handle_reminder_action.dart';
import '../features/prayer/domain/usecases/schedule_upcoming_azans.dart';
import '../features/prayer/domain/usecases/sync_native_state.dart';
import 'providers.dart' show maxPendingNotificationsForPlatform;

/// Re-schedules the azans with no UI and no Riverpod. Used by the background
/// (WorkManager) isolate, which shares no state with the app.
///
/// Returns the scheduling result so callers can log it.
Future<Result<ScheduleReport>> runHeadlessReschedule() async {
  WidgetsFlutterBinding.ensureInitialized();
  setupLogging();
  await initializeTimezones();

  final plugin = FlutterLocalNotificationsPlugin();
  await LocalNotificationScheduler.initialize(plugin);

  final prefs = await SharedPreferences.getInstance();
  // Another isolate (the UI) may have written settings since this one cached them.
  await prefs.reload();
  // The reminders need to know what is already prayed, so open the database.
  final db = AppDatabase();
  try {
    final settingsRepo = SettingsRepositoryImpl(SettingsLocalDataSource(prefs));
    final useCase = ScheduleUpcomingAzans(
      settingsRepo,
      const AdhanCalculator(),
      LocalNotificationScheduler(plugin),
      systemClock,
      reminderState: DriftReminderState(
        logs: db.prayerLogsDao,
        pauses: db.pauseRangesDao,
        mutes: ReminderMuteStore(PrefsKeyValueStore(prefs)),
      ),
      maxPending: maxPendingNotificationsForPlatform,
      nativeSync: SyncNativeState(settingsRepo, const AdhanCalculator(), const MethodChannelNativeBridge(), systemClock),
      dailyReminder: (settings, day, next) => classReminderFor(prefs, settings, day, next),
    );
    final result = await useCase();
    appLog.info(result.when(
      success: (r) => 'Background reschedule: ${r.scheduledCount} notifications over ${r.days} days',
      failure: (f) => 'Background reschedule failed: ${f.message}',
    ));
    return result;
  } finally {
    await db.close();
  }
}

/// Runs when the user taps a button on a reminder while the app is closed
/// ("Prayed" or "Stop reminders"). It must be a top-level function.
@pragma('vm:entry-point')
Future<void> notificationBackgroundHandler(NotificationResponse response) async {
  WidgetsFlutterBinding.ensureInitialized();
  setupLogging();
  await initializeTimezones();

  final plugin = FlutterLocalNotificationsPlugin();
  await LocalNotificationScheduler.initialize(plugin);
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final db = AppDatabase();
  try {
    final taskSettings = await SettingsRepositoryImpl(SettingsLocalDataSource(prefs)).load();
    PrayerTimeResolver resolver = (date, prayer) {
      final name = PrayerName.values.where((p) => p.name == prayer).firstOrNull;
      return name == null ? null : const AdhanCalculator().compute(date, taskSettings).times[name];
    };
    if (await handleTaskNotificationAction(db, actionId: response.actionId, payload: response.payload, prayerTime: resolver)) {
      appLog.info('Background task action ${response.actionId}');
      return;
    }
    final mutes = ReminderMuteStore(PrefsKeyValueStore(prefs));
    final repo = PrayerRepositoryImpl(const AdhanCalculator(), db.prayerLogsDao);
    final handler = HandleReminderAction(
      scheduler: LocalNotificationScheduler(plugin),
      mute: (date, prayer) => mutes.mute(date, prayer, today: systemClock()),
      markPrayed: (date, prayer) => repo.setDone(date, prayer, done: true),
    );
    final outcome = await handler(actionId: response.actionId, payload: response.payload);
    appLog.info('Background reminder action ${response.actionId}: $outcome');
  } catch (error, stackTrace) {
    appLog.severe('Background reminder action failed', error, stackTrace);
  } finally {
    await db.close();
  }
}


/// Saves the bank transactions waiting in the native capture queue, with no UI.
/// WorkManager runs this regularly so transactions reach the Bank tab even when
/// the app is closed.
Future<void> runHeadlessCaptureDrain() async {
  WidgetsFlutterBinding.ensureInitialized();
  setupLogging();
  // The app may have saved things since this isolate last read its settings.
  await (await SharedPreferences.getInstance()).reload();
  final db = AppDatabase();
  try {
    await drainCaptureQueue(db);
  } finally {
    await db.close();
  }
}

/// Saves the latest news for reading offline, with no UI.
Future<void> runHeadlessNews() async {
  WidgetsFlutterBinding.ensureInitialized();
  setupLogging();
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final client = http.Client();
  try {
    await OfflineNews(
      client,
      await NewsStore.open(),
      systemClock,
      alsoKeep: () => NewsMarks.decode(prefs.getString(newsMarksKey)).kept,
    ).refreshIfOld();
  } finally {
    client.close();
  }
}
