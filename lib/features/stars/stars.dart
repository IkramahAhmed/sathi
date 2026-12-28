import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/storage/app_database.dart';
import '../news/presentation/news_providers.dart';
import '../prayer/domain/entities/prayer_name.dart';
import '../prayer/presentation/providers/prayer_providers.dart';
import '../prayer/presentation/providers/tracker_providers.dart';
import '../tasks/data/task_reminders.dart' show dateKey;
import '../udhaar/presentation/udhaar_providers.dart';

/// Every good thing the user finishes is a star: a prayer, a task, a settled person,
/// a story read, money saved or a fast kept. Nothing new is stored for this, except
/// the days money was put into a goal, which the goals themselves do not remember.
const _savingDaysKey = 'goal_saving_days';

final _completedProvider = StreamProvider<List<Task>>(
  (ref) => ref.watch(appDatabaseProvider).tasksDao.watchCompleted(null),
);
final _fastsProvider = StreamProvider<List<FastLog>>(
  (ref) => ref.watch(appDatabaseProvider).fastLogsDao.watchAll(),
);

/// The days money went into a savings goal, one entry each time.
final savingDaysProvider = NotifierProvider<SavingDays, List<String>>(SavingDays.new);

class SavingDays extends Notifier<List<String>> {
  @override
  List<String> build() => ref.watch(sharedPreferencesProvider).getStringList(_savingDaysKey) ?? const [];

  Future<void> add(DateTime day) async {
    // Only the last week is ever shown.
    final days = [...state, dateKey(day)];
    state = days.length > 60 ? days.sublist(days.length - 60) : days;
    await ref.read(sharedPreferencesProvider).setStringList(_savingDaysKey, state);
  }
}

/// The days on which someone's balance came back to zero.
List<String> settledDays(List<UdhaarEntry> entries, Set<int> contacts) {
  final sorted = [
    for (final e in entries)
      if (contacts.contains(e.contactId)) e,
  ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
  final balance = <int, double>{};
  final days = <String>[];
  for (final e in sorted) {
    final now = (balance[e.contactId] ?? 0) + (e.type == 'gave' ? e.amount : -e.amount);
    balance[e.contactId] = now.abs() < 0.005 ? 0 : now;
    if (balance[e.contactId] == 0) days.add(dateKey(e.createdAt.toLocal()));
  }
  return days;
}

/// Stars for the last seven days, today last.
final weekStarsProvider = Provider<List<int>>((ref) {
  final today = ref.watch(todayDateProvider);
  final prayers = ref.watch(doneByDateProvider).value ?? const <String, Set<PrayerName>>{};
  final marks = ref.watch(newsMarksProvider);
  final people = {for (final c in ref.watch(udhaarContactsProvider).value ?? const <UdhaarContact>[]) c.id};
  final all = <String>[
    for (final task in ref.watch(_completedProvider).value ?? const <Task>[])
      if (task.completedAt case final at?) dateKey(at.toLocal()),
    ...settledDays(ref.watch(udhaarEntriesProvider).value ?? const [], people),
    for (final item in ref.watch(savedNewsProvider).value?.items ?? const [])
      if (marks.isRead(item)) ?item.date,
    ...ref.watch(savingDaysProvider),
    for (final fast in ref.watch(_fastsProvider).value ?? const <FastLog>[])
      if (fast.status == 'kept' || fast.status == 'made_up') fast.date,
  ];
  final count = <String, int>{};
  for (final day in all) {
    count[day] = (count[day] ?? 0) + 1;
  }
  return [
    for (var i = 6; i >= 0; i--)
      if (dateKey(DateTime(today.year, today.month, today.day - i)) case final key)
        (count[key] ?? 0) + (prayers[key]?.length ?? 0),
  ];
});

final todayStarsProvider = Provider<int>((ref) => ref.watch(weekStarsProvider).last);
