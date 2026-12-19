import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/storage/app_database.dart';
import '../../prayer/presentation/providers/prayer_providers.dart' show todayDateProvider;
import '../domain/task_series.dart';

/// How far back the history looks, in days.
const kRepeatingHistoryDays = 400;

final repeatingTasksProvider = StreamProvider<List<Task>>(
  (ref) => ref.watch(appDatabaseProvider).tasksDao.watchRepeating(),
);

/// Every done day of every repeating task, as `seriesKey -> days`.
final repeatingDoneDaysProvider = StreamProvider<Map<String, Set<String>>>((ref) {
  final today = ref.watch(todayDateProvider);
  final from = DateTime(today.year, today.month, today.day - kRepeatingHistoryDays);
  return ref.watch(appDatabaseProvider).taskDoneDaysDao.watchSince(dayKeyOf(from));
});

/// The repeating tasks as series.
final repeatingSeriesProvider = Provider<List<RepeatingSeries>>(
  (ref) => repeatingSeries(ref.watch(repeatingTasksProvider).value ?? const []),
);

/// How many days of daily tasks were not ticked in the last week, all tasks together.
final missedRepeatingCountProvider = Provider<int>((ref) {
  final today = ref.watch(todayDateProvider);
  final done = ref.watch(repeatingDoneDaysProvider).value ?? const {};
  var n = 0;
  for (final s in ref.watch(repeatingSeriesProvider)) {
    if (s.recurrence != 'daily') continue;
    n += missedDays(today: today, start: s.start, doneDays: done[s.key] ?? const {}).length;
  }
  return n;
});
