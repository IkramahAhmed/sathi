import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/core/storage/app_database.dart';

/// Opening an older database must keep everything in it. Version 18 only adds a table
/// (the history of repeating tasks) and fills it from tasks that were already finished.
void main() {
  late Directory dir;
  late File file;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('saathi_migration');
    file = File('${dir.path}/old.sqlite');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('upgrading from 17 keeps all saved data and fills the history', () async {
    // A database as it was at version 17: no history table.
    final old = AppDatabase(NativeDatabase(file));
    await old.expensesDao.add(ExpensesCompanion.insert(
      amount: 1300, category: 'food', date: '2026-12-07', source: const Value('bank'), createdAt: DateTime.utc(2026, 12, 7),
    ));
    await old.udhaarDao.addContact(UdhaarContactsCompanion.insert(name: 'Ali', createdAt: DateTime.utc(2026)));
    await old.tasksDao.addTask(TasksCompanion.insert(
      title: 'Medicine', dueDate: const Value('2026-12-10'), recurrence: const Value('daily'),
      isCompleted: const Value(true), createdAt: DateTime.utc(2026, 12, 1),
    ));
    await old.tasksDao.addTask(TasksCompanion.insert(
      title: 'Medicine', dueDate: const Value('2026-12-11'), recurrence: const Value('daily'), createdAt: DateTime.utc(2026, 12, 1),
    ));
    await old.tasksDao.addTask(TasksCompanion.insert(
      title: 'Once', dueDate: const Value('2026-12-10'), isCompleted: const Value(true), createdAt: DateTime.utc(2026, 12, 1),
    ));
    await old.customStatement('DROP TABLE task_done_days');
    await old.customStatement('PRAGMA user_version = 17');
    await old.close();

    // Opening it with the new app upgrades it.
    final db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);

    expect((await db.select(db.expenses).get()).single.amount, 1300);
    expect((await db.select(db.udhaarContacts).get()).single.name, 'Ali');
    final tasks = await db.select(db.tasks).get();
    expect(tasks, hasLength(3));
    expect(tasks.where((t) => t.isCompleted), hasLength(2));

    final history = await db.select(db.taskDoneDays).get();
    expect(history.map((r) => r.day), ['2026-12-10'], reason: 'only the finished repeating task');
    expect(history.single.seriesKey, 'medicine|daily|');
  });

  test('a brand new database starts with an empty history', () async {
    final db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);
    expect(await db.select(db.taskDoneDays).get(), isEmpty);
  });
}
