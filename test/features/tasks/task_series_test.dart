import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/core/storage/app_database.dart';
import 'package:saathi/features/tasks/data/task_reminders.dart';
import 'package:saathi/features/tasks/domain/task_series.dart';

Task task(int id, String title, String rec, {String? due, bool done = false, int? list, String created = '2026-12-01'}) => Task(
  id: id,
  title: title,
  dueDate: due,
  dueTime: null,
  priority: 'normal',
  isCompleted: done,
  completedAt: done ? DateTime.utc(2026, 12, 5) : null,
  recurrence: rec,
  note: '',
  listId: list,
  remindBefore: 0,
  prayerAnchor: null,
  prayerOffset: 0,
  amount: null,
  billCategory: null,
  createdAt: DateTime.parse('${created}T08:00:00'),
);

void main() {
  group('series key', () {
    test('ignores case and spaces, but not the repeat or the list', () {
      expect(taskSeriesKey(task(1, ' Medicine ', 'daily')), taskSeriesKey(task(2, 'medicine', 'daily')));
      expect(taskSeriesKey(task(1, 'Medicine', 'daily')), isNot(taskSeriesKey(task(2, 'Medicine', 'weekly'))));
      expect(taskSeriesKey(task(1, 'Medicine', 'daily', list: 1)), isNot(taskSeriesKey(task(2, 'Medicine', 'daily'))));
    });
  });

  group('missedDays', () {
    final today = DateTime(2026, 12, 14);
    test('lists days not ticked in the last week, newest first, never today', () {
      final m = missedDays(today: today, start: DateTime(2026, 12, 1), doneDays: {'2026-12-12', '2026-12-10'});
      expect(m.map(dayKeyOf).toList(), ['2026-12-13', '2026-12-11', '2026-12-09', '2026-12-08', '2026-12-07']);
    });
    test('does not go back before the task existed', () {
      final m = missedDays(today: today, start: DateTime(2026, 12, 12), doneDays: {});
      expect(m.map(dayKeyOf).toList(), ['2026-12-13', '2026-12-12']);
    });
    test('nothing missed when everything is ticked', () {
      final all = {for (var d = 1; d <= 13; d++) '2026-12-${d.toString().padLeft(2, '0')}'};
      expect(missedDays(today: today, start: DateTime(2026, 12, 1), doneDays: all), isEmpty);
    });
    test('a task made today has no missed days', () {
      expect(missedDays(today: today, start: today, doneDays: {}), isEmpty);
    });
  });

  group('repeatingSeries', () {
    test('joins the copies of one task and ignores one-off tasks', () {
      final s = repeatingSeries([
        task(1, 'Medicine', 'daily', due: '2026-12-01', done: true, created: '2026-12-01'),
        task(2, 'Medicine', 'daily', due: '2026-12-02', created: '2026-12-02'),
        task(3, 'Buy milk', 'none', due: '2026-12-02'),
      ]);
      expect(s, hasLength(1));
      expect(s.single.title, 'Medicine');
      expect(s.single.start, DateTime(2026, 12, 1));
      expect(s.single.pending!.id, 2);
    });
    test('start is the earliest due date if that is before it was created', () {
      final s = repeatingSeries([task(1, 'Gym', 'daily', due: '2026-11-20', created: '2026-12-01')]);
      expect(s.single.start, DateTime(2026, 11, 20));
    });
  });

  group('history is kept in the database', () {
    late AppDatabase db;
    setUp(() => db = AppDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('ticking a day twice keeps one row; unticking removes only that day', () async {
      final dao = db.taskDoneDaysDao;
      await dao.markDone('medicine|daily|', '2026-12-10', DateTime.utc(2026, 12, 14));
      await dao.markDone('medicine|daily|', '2026-12-10', DateTime.utc(2026, 12, 14));
      await dao.markDone('medicine|daily|', '2026-12-11', DateTime.utc(2026, 12, 14));
      await dao.markDone('gym|daily|', '2026-12-10', DateTime.utc(2026, 12, 14));
      expect(await dao.daysFor('medicine|daily|'), {'2026-12-10', '2026-12-11'});
      await dao.unmark('medicine|daily|', '2026-12-10');
      expect(await dao.daysFor('medicine|daily|'), {'2026-12-11'});
      expect(await dao.daysFor('gym|daily|'), {'2026-12-10'});
    });

    test('watchSince gives days grouped by task and skips older ones', () async {
      final dao = db.taskDoneDaysDao;
      await dao.markDone('a|daily|', '2026-01-01', DateTime.utc(2026));
      await dao.markDone('a|daily|', '2026-12-01', DateTime.utc(2026));
      await dao.markDone('b|weekly|', '2026-12-02', DateTime.utc(2026));
      final map = await dao.watchSince('2026-06-01').first;
      expect(map, {
        'a|daily|': {'2026-12-01'},
        'b|weekly|': {'2026-12-02'},
      });
    });

    test('a repeating task can be listed with watchRepeating, one-off tasks are not', () async {
      await db.tasksDao.addTask(TasksCompanion.insert(title: 'Once', createdAt: DateTime.utc(2026)));
      await db.tasksDao.addTask(
        TasksCompanion.insert(title: 'Daily', recurrence: const Value('daily'), createdAt: DateTime.utc(2026)),
      );
      final rows = await db.tasksDao.watchRepeating().first;
      expect(rows.map((t) => t.title), ['Daily']);
    });

    test('finishing a repeating task records the day it was due, reopening takes it out', () async {
      final id = await db.tasksDao.addTask(
        TasksCompanion.insert(
          title: 'Medicine',
          dueDate: const Value('2026-12-10'),
          recurrence: const Value('daily'),
          createdAt: DateTime.utc(2026, 12, 1),
        ),
      );
      final t = (await db.tasksDao.getTask(id))!;
      final key = taskSeriesKey(t);
      await recordSeriesDay(db, t, now: DateTime(2026, 12, 14));
      expect(await db.taskDoneDaysDao.daysFor(key), {'2026-12-10'});
      await unrecordSeriesDay(db, t);
      expect(await db.taskDoneDaysDao.daysFor(key), isEmpty);
    });

    test('a task with no due date is recorded under the day it was finished', () async {
      final id = await db.tasksDao.addTask(
        TasksCompanion.insert(title: 'Walk', recurrence: const Value('daily'), createdAt: DateTime.utc(2026, 12, 1)),
      );
      final t = (await db.tasksDao.getTask(id))!;
      await recordSeriesDay(db, t, now: DateTime(2026, 12, 14, 9));
      expect(await db.taskDoneDaysDao.daysFor(taskSeriesKey(t)), {'2026-12-14'});
    });

    test('a one-off task leaves no history', () async {
      final id = await db.tasksDao.addTask(TasksCompanion.insert(title: 'Once', createdAt: DateTime.utc(2026)));
      await recordSeriesDay(db, (await db.tasksDao.getTask(id))!, now: DateTime(2026, 12, 14));
      expect(await db.select(db.taskDoneDays).get(), isEmpty);
    });

    test('the next copy of a daily task never lands on a day already past', () {
      final t = task(1, 'Medicine', 'daily', due: '2026-12-10');
      expect(dayKeyOf(nextOccurrence(t, DateTime(2026, 12, 14))), '2026-12-15');
    });
  });
}
