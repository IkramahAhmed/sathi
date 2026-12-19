import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/core/storage/app_database.dart';
import 'package:saathi/features/khata/presentation/widgets/bank_summary.dart';

import '../../support/harness.dart';

void main() {
  setUpAll(Harness.setUpAll);
  final now = DateTime.utc(2026, 10, 15, 7);

  Expense tx(int id, String type, double amount, String date, String note) => Expense(
    id: id, amount: amount, category: 'other', type: type, note: note, date: date,
    createdAt: DateTime.parse('${date}T10:00:00'), source: 'bank',
  );

  Future<Harness> pump(WidgetTester tester, {String? bank}) async {
    final h = await Harness.pump(
      tester,
      home: Scaffold(
        body: BankSummaryCard(
          month: DateTime(2026, 10),
          bank: bank,
          thisMonth: [
            tx(1, 'expense', 1300, '2026-10-07', 'Meezan: debited'),
            tx(2, 'expense', 670, '2026-10-08', 'NayaPay: spent'),
            tx(3, 'income', 2750, '2026-10-09', 'Meezan: received'),
          ],
        ),
      ),
      now: now,
    );
    // Last month's entries come from the database.
    Future<void> add(double amount, String type, String date, String note) => h.db.expensesDao.add(
      ExpensesCompanion.insert(
        amount: amount, category: 'other', type: Value(type), note: Value(note), date: date,
        source: const Value('bank'), createdAt: DateTime.parse('${date}T10:00:00'),
      ),
    );
    await add(500, 'expense', '2026-09-20', 'Meezan: debited');
    await add(100, 'expense', '2026-09-21', 'NayaPay: spent');
    await add(900, 'income', '2026-09-22', 'Meezan: received');
    await add(7000, 'expense', '2026-08-30', 'Meezan: older');
    await Harness.settle(tester);
    // Unmount before the database closes, so no live query is left open.
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 100));
    });
    return h;
  }

  testWidgets('shows this month and the month before, all banks', (tester) async {
    await pump(tester);
    expect(find.text('October 2026'), findsOneWidget);
    expect(find.textContaining('Spent  '), findsNWidgets(2));
    expect(find.textContaining('Rs 1,970'), findsOneWidget, reason: 'spent this month');
    expect(find.textContaining('Rs 2,750'), findsOneWidget, reason: 'received this month');
    expect(find.textContaining('September'), findsOneWidget);
    expect(find.textContaining('Rs 600'), findsOneWidget, reason: 'spent last month, August is not counted');
    expect(find.textContaining('Rs 900'), findsOneWidget, reason: 'received last month');
  });

  testWidgets('follows the selected bank', (tester) async {
    await pump(tester, bank: 'Meezan');
    expect(find.textContaining('Rs 1,300'), findsOneWidget);
    expect(find.textContaining('Rs 500'), findsOneWidget);
  });

  testWidgets('the download button opens the statement choices', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('bank-statement')));
    await tester.pumpAndSettle();
    expect(find.text('Bank statement'), findsOneWidget);
    expect(find.text('This month'), findsOneWidget);
    expect(find.text('Last 3 months'), findsOneWidget);
    expect(find.text('Last 6 months'), findsOneWidget);
    expect(find.text('Last 12 months (1 year)'), findsOneWidget);
    expect(find.text('Pick dates'), findsOneWidget);
  });
}
