import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/core/storage/app_database.dart';
import 'package:saathi/features/khata/domain/bank_statement.dart';

Expense tx(int id, String type, double amount, String date, {String note = 'Meezan: alert'}) => Expense(
  id: id,
  amount: amount,
  category: 'other',
  type: type,
  note: note,
  date: date,
  createdAt: DateTime.parse('${date}T10:00:00'),
  source: 'bank',
);

void main() {
  final entries = [
    tx(1, 'expense', 1300, '2026-11-20'),
    tx(2, 'income', 2750, '2026-11-25', note: 'NayaPay: got money'),
    tx(3, 'expense', 670, '2026-12-07', note: 'NayaPay: spent'),
    tx(4, 'expense', 300, '2026-12-07'),
  ];

  test('totals split money out and in', () {
    final t = bankTotals(entries);
    expect(t.spent, 2270);
    expect(t.received, 2750);
    expect(t.count, 4);
    expect(t.net, 480);
  });

  test('totals can be limited to one bank', () {
    expect(bankTotals(entries, bank: 'NayaPay').spent, 670);
    expect(bankTotals(entries, bank: 'Meezan').received, 0);
  });

  test('month totals are grouped and oldest first', () {
    final m = bankMonthlyTotals(entries.reversed);
    expect(m.keys.toList(), ['2026-11', '2026-12']);
    expect(m['2026-12']!.spent, 970);
    expect(m['2026-11']!.received, 2750);
  });

  test('bank name comes from the note', () {
    expect(bankNameOf(tx(9, 'expense', 1, '2026-12-01', note: 'Meezan **8406: hello')), 'Meezan **8406');
    expect(bankNameOf(tx(9, 'expense', 1, '2026-12-01', note: '')), 'Bank');
  });

  test('"last N months" starts on the first of the month, this one included', () {
    expect(statementStart(DateTime(2026, 12, 15), 1), DateTime(2026, 12));
    expect(statementStart(DateTime(2026, 12, 15), 6), DateTime(2026, 7));
    expect(statementStart(DateTime(2026, 3, 2), 12), DateTime(2025, 4));
  });

  test('dates are written the way entries store them', () {
    expect(statementDateKey(DateTime(2026, 7, 4)), '2026-07-04');
  });
}
