import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/core/storage/app_database.dart';
import 'package:saathi/features/tasks/presentation/screens/repeating_tasks_screen.dart';

import '../../support/harness.dart';

void main() {
  setUpAll(Harness.setUpAll);

  // Thursday 2026-10-15, noon in Karachi.
  final now = DateTime.utc(2026, 10, 15, 7);
  const key = 'medicine|daily|';

  Future<Harness> pump(WidgetTester tester, {Widget? home, bool withTask = true}) async {
    final h = await Harness.pump(
      tester,
      home: home ?? const RepeatingTasksScreen(),
      now: now,
      size: const Size(420, 2400),
    );
    if (withTask) {
      // A daily task that exists since 8 Oct, waiting for today.
      await h.db.tasksDao.addTask(TasksCompanion.insert(
        title: 'Medicine',
        dueDate: const Value('2026-10-15'),
        recurrence: const Value('daily'),
        createdAt: DateTime(2026, 10, 8, 9),
      ));
      await h.db.taskDoneDaysDao.markDone(key, '2026-10-13', DateTime.utc(2026, 10, 13));
      await Harness.settle(tester);
    }
    return h;
  }

  testWidgets('says so when there are no repeating tasks', (tester) async {
    await pump(tester, withTask: false);
    expect(find.textContaining('No repeating tasks yet'), findsOneWidget);
  });

  testWidgets('lists the days not ticked since the task began, but not the ticked or today', (tester) async {
    await pump(tester);
    expect(find.text('Medicine'), findsOneWidget);
    for (final d in ['14', '12', '11', '10', '09', '08']) {
      expect(find.byKey(ValueKey('missed-$key-2026-10-$d')), findsOneWidget, reason: 'Oct $d');
    }
    expect(find.byKey(const ValueKey('missed-$key-2026-10-13')), findsNothing, reason: 'ticked');
    expect(find.byKey(const ValueKey('missed-$key-2026-10-15')), findsNothing, reason: 'today');
    expect(find.byKey(const ValueKey('missed-$key-2026-10-07')), findsNothing, reason: 'before it existed');
  });

  testWidgets('tapping a missed day ticks it', (tester) async {
    final h = await pump(tester);
    await tester.tap(find.byKey(const ValueKey('missed-$key-2026-10-14')));
    await Harness.settle(tester);
    expect(await h.db.taskDoneDaysDao.daysFor(key), {'2026-10-13', '2026-10-14'});
    expect(find.byKey(const ValueKey('missed-$key-2026-10-14')), findsNothing);
  });

  testWidgets('any past day in the calendar can be ticked and unticked again', (tester) async {
    final h = await pump(tester);
    final cell = find.byKey(const ValueKey('series-day-$key-2026-10-09'));
    await tester.ensureVisible(cell);
    await tester.tap(cell);
    await Harness.settle(tester);
    expect(await h.db.taskDoneDaysDao.daysFor(key), contains('2026-10-09'));
    await tester.tap(cell);
    await Harness.settle(tester);
    expect(await h.db.taskDoneDaysDao.daysFor(key), isNot(contains('2026-10-09')));
  });

  testWidgets('future days cannot be ticked', (tester) async {
    await pump(tester);
    final cell = tester.widget<InkWell>(find.byKey(const ValueKey('series-day-$key-2026-10-20')));
    expect(cell.onTap, isNull);
  });

  testWidgets('a weekly task shows no missed days, only the calendar', (tester) async {
    final h = await pump(tester, withTask: false);
    await h.db.tasksDao.addTask(TasksCompanion.insert(
      title: 'Laundry',
      dueDate: const Value('2026-10-17'),
      recurrence: const Value('weekly'),
      createdAt: DateTime(2026, 9, 1),
    ));
    await Harness.settle(tester);
    expect(find.text('Laundry'), findsOneWidget);
    expect(find.text('Not ticked'), findsNothing);
  });

  testWidgets('the note on the Tasks screen counts the missed days and opens the screen', (tester) async {
    var opened = false;
    await pump(tester, home: Scaffold(body: RepeatingNudge(onOpen: () => opened = true)));
    expect(find.text('6 days not ticked in repeating tasks'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('repeating-nudge')));
    expect(opened, isTrue);
  });

  testWidgets('the note is hidden when nothing is missed', (tester) async {
    await pump(tester, home: Scaffold(body: RepeatingNudge(onOpen: () {})), withTask: false);
    expect(find.byKey(const ValueKey('repeating-nudge')), findsNothing);
  });
}
