import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/app/providers.dart';
import 'package:saathi/core/storage/app_database.dart';
import 'package:saathi/features/khata/presentation/providers/khata_providers.dart';
import 'package:saathi/features/khata/presentation/screens/budget_screen.dart';

import '../../support/harness.dart';

void main() {
  setUpAll(Harness.setUpAll);
  final now = DateTime.utc(2026, 10, 15, 7);

  /// The screen wraps amounts in invisible direction marks (for Urdu), so match without them.
  Finder plain(String text) => find.byWidgetPredicate(
        (w) => w is Text && (w.data ?? '').replaceAll(RegExp('[\u2066\u2069]'), '') == text,
      );

  Future<void> add(Harness h, double amount, String date, {String category = 'food', String source = 'manual'}) =>
      h.db.expensesDao.add(ExpensesCompanion.insert(
        amount: amount,
        category: category,
        date: date,
        source: Value(source),
        createdAt: DateTime.parse('${date}T10:00:00'),
      ));

  Future<Harness> pump(WidgetTester tester, {double? foodBudget}) async {
    final h = await Harness.pump(tester, home: const BudgetScreen(), now: now, size: const Size(420, 2400));
    if (foodBudget != null) {
      await h.container.read(sharedPreferencesProvider).setDouble('khata_budget_food', foodBudget);
      h.container.invalidate(budgetNotifierProvider);
    }
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
    });
    return h;
  }

  testWidgets('under budget: green-ish bar, this month and last month shown', (tester) async {
    final h = await pump(tester, foodBudget: 6000);
    await add(h, 1500, '2026-10-03');
    await add(h, 900, '2026-09-10');
    await Harness.settle(tester);
    expect(find.byKey(const ValueKey('budget-bar')), findsOneWidget);
    expect(plain('This month Rs 1,500 · Last month Rs 900'), findsOneWidget);
    expect(find.textContaining('Over budget'), findsNothing);
  });

  testWidgets('over budget: says by how much', (tester) async {
    final h = await pump(tester, foodBudget: 6000);
    await add(h, 6000, '2026-10-03');
    await add(h, 500, '2026-10-04');
    await Harness.settle(tester);
    expect(plain('Over budget by Rs 500'), findsOneWidget);
  });

  testWidgets('bank entries and income never count', (tester) async {
    final h = await pump(tester, foodBudget: 6000);
    await add(h, 5000, '2026-10-03', source: 'bank');
    await h.db.expensesDao.add(ExpensesCompanion.insert(
      amount: 8000, category: 'food', date: '2026-10-05', type: const Value('income'),
      createdAt: DateTime(2026, 10, 5),
    ));
    await add(h, 100, '2026-10-06');
    await Harness.settle(tester);
    expect(plain('This month Rs 100 · Last month Rs 0'), findsOneWidget);
  });

  testWidgets('a category with no budget and no spending shows no line', (tester) async {
    await pump(tester);
    await Harness.settle(tester);
    expect(find.byKey(const ValueKey('budget-bar')), findsNothing);
    expect(find.textContaining('This month'), findsNothing);
  });
}
