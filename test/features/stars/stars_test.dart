import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/app/look.dart';
import 'package:saathi/app/look_picker.dart';
import 'package:saathi/app/providers.dart';
import 'package:saathi/core/storage/app_database.dart';
import 'package:saathi/features/khata/presentation/screens/goals_screen.dart';
import 'package:saathi/features/prayer/domain/entities/prayer_name.dart';
import 'package:saathi/features/prayer/presentation/providers/prayer_providers.dart';
import 'package:saathi/features/stars/stars.dart';
import 'package:saathi/features/tasks/presentation/screens/tasks_screen.dart';
import 'package:saathi/features/udhaar/presentation/screens/udhaar_list_screen.dart';

import '../../support/harness.dart';

UdhaarEntry _entry(int id, int contact, double amount, String type, int day) => UdhaarEntry(
  id: id,
  contactId: contact,
  amount: amount,
  type: type,
  note: '',
  date: '2026-12-${'$day'.padLeft(2, '0')}',
  createdAt: DateTime(2026, 12, day, 12),
);

void main() {
  setUpAll(Harness.setUpAll);

  final now = DateTime.now();
  String key(DateTime d) => d.toIso8601String().substring(0, 10);

  test('a person is settled on the day the balance comes back to zero', () {
    final entries = [
      _entry(3, 1, 200, 'received', 5),
      _entry(1, 1, 500, 'gave', 1),
      _entry(2, 1, 300, 'received', 3),
      _entry(4, 2, 100, 'gave', 6),
      _entry(5, 9, 100, 'gave', 6),
      _entry(6, 9, 100, 'received', 7),
    ];
    expect(settledDays(entries, {1, 2}), ['2026-12-05'], reason: 'person 9 is in the private vault');
    expect(settledDays(entries, {1, 2, 9}), ['2026-12-05', '2026-12-07']);
  });

  testWidgets('prayers and saved money become stars', (tester) async {
    final h = await Harness.pump(tester, home: const Scaffold(body: LookPicker()), now: now);
    h.container.listen(weekStarsProvider, (_, _) {});
    await Harness.settle(tester);
    expect(h.container.read(todayStarsProvider), 0);
    final today = h.container.read(todayDateProvider);
    await h.container.read(prayerRepositoryProvider).setDone(today, PrayerName.fajr, done: true);
    await h.container.read(savingDaysProvider.notifier).add(today);
    await Harness.settle(tester);
    expect(h.container.read(todayStarsProvider), 2);
    expect(h.container.read(weekStarsProvider), hasLength(7));
  });

  testWidgets('the chosen look is remembered', (tester) async {
    final h = await Harness.pump(tester, home: const Scaffold(body: LookPicker()), now: now);
    expect(h.container.read(lookProvider), AppLook.auto);
    await tester.tap(find.byKey(const ValueKey('look-night')));
    await tester.pump();
    expect(h.container.read(themeProvider).brightness, Brightness.dark);
    await tester.tap(find.byKey(const ValueKey('look-morning')));
    await tester.pump();
    expect(h.container.read(themeProvider).brightness, Brightness.light);
    h.container.invalidate(lookProvider);
    expect(h.container.read(lookProvider), AppLook.morning);
  });

  testWidgets('the quick box adds a task for today', (tester) async {
    final h = await Harness.pump(tester, home: const TasksScreen(), now: now);
    await Harness.settle(tester);
    await tester.enterText(find.byKey(const ValueKey('quick-task')), '  Call the bank ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await Harness.settle(tester);
    final task = (await h.db.select(h.db.tasks).get()).single;
    expect((task.title, task.dueDate, task.isCompleted), ('Call the bank', key(now), false));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await Harness.settle(tester);
    expect(await h.db.select(h.db.tasks).get(), hasLength(1), reason: 'an empty box adds nothing');
  });

  testWidgets('Add puts money into a goal', (tester) async {
    final h = await Harness.pump(tester, home: const GoalsScreen(), now: now);
    await h.db.into(h.db.savingsGoals).insert(SavingsGoalsCompanion.insert(name: 'Laptop', target: 1000, createdAt: now));
    await Harness.settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '250');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect((await h.db.select(h.db.savingsGoals).get()).single.saved, 250);
    expect(h.container.read(savingDaysProvider), [key(now)]);
  });

  testWidgets('Settle asks first, then brings the balance to zero', (tester) async {
    final h = await Harness.pump(tester, home: const UdhaarListScreen(), now: now);
    final id = await h.db.udhaarDao.addContact(UdhaarContactsCompanion.insert(name: 'Ali', createdAt: now));
    await h.db.udhaarDao.addEntry(
      UdhaarEntriesCompanion.insert(contactId: id, amount: 700, type: 'gave', date: key(now), createdAt: now),
    );
    await Harness.settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Settle'));
    await tester.pumpAndSettle();
    expect(await h.db.select(h.db.udhaarEntries).get(), hasLength(1), reason: 'not before the user agrees');
    await tester.tap(find.text('Settle up').last);
    await tester.pumpAndSettle();
    final entries = await h.db.select(h.db.udhaarEntries).get();
    expect(entries.map((e) => (e.type, e.amount)), [('gave', 700.0), ('received', 700.0)]);
    expect(find.widgetWithText(FilledButton, 'Settle'), findsNothing);
  });
}
