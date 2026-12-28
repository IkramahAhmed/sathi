import 'package:flutter/foundation.dart';
import 'package:workmanager/workmanager.dart';

import '../../app/headless.dart';
import '../../features/khata/background/recurring_check.dart';
import '../../features/udhaar/background/udhaar_overdue_check.dart';
import '../utils/logger.dart';

const String kRescheduleTaskName = 'saathi.rescheduleAzans';
const String kRescheduleUniqueName = 'saathi.dailyReschedule';
const String kCaptureDrainTaskName = 'saathi.captureDrain';
const String kCaptureDrainUniqueName = 'saathi.captureDrain.periodic';
const String kNewsTaskName = 'saathi.offlineNews';
const String kNewsUniqueName = 'saathi.offlineNews.periodic';

/// Entry point run by WorkManager in a background isolate. Best-effort: if the
/// OS never runs it, the app still re-schedules on every start and resume.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      if (task == kCaptureDrainTaskName) {
        await runHeadlessCaptureDrain();
        return true;
      }
      if (task == kNewsTaskName) {
        await runHeadlessNews();
        return true;
      }
      final result = await runHeadlessReschedule();
      await runHeadlessUdhaarCheck();
      await runHeadlessRecurringCheck();
      return result.isSuccess;
    } catch (error, stackTrace) {
      appLog.severe('Background task crashed', error, stackTrace);
      return false;
    }
  });
}

/// Registers the daily background re-schedule (Android).
abstract final class WorkmanagerBootstrap {
  static Future<void> init() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      // iOS needs BGTaskScheduler setup in the Runner; foreground rescheduling
      // on start/resume covers it until that is configured.
      return;
    }
    try {
      await Workmanager().initialize(callbackDispatcher);
      await Workmanager().registerPeriodicTask(
        kRescheduleUniqueName,
        kRescheduleTaskName,
        frequency: const Duration(hours: 24),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
        constraints: Constraints(
          networkType: NetworkType.notRequired,
          requiresBatteryNotLow: false,
        ),
      );
      // Saves queued bank transactions even when the app has not been opened.
      await Workmanager().registerPeriodicTask(
        kCaptureDrainUniqueName,
        kCaptureDrainTaskName,
        frequency: const Duration(minutes: 15),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
        constraints: Constraints(networkType: NetworkType.notRequired, requiresBatteryNotLow: false),
      );
      // Saves the news for reading without internet. Runs only when online.
      await Workmanager().registerPeriodicTask(
        kNewsUniqueName,
        kNewsTaskName,
        frequency: const Duration(hours: 3),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
        constraints: Constraints(networkType: NetworkType.connected, requiresBatteryNotLow: true),
      );
    } catch (error, stackTrace) {
      appLog.warning('Could not register the daily background task', error, stackTrace);
    }
  }
}
