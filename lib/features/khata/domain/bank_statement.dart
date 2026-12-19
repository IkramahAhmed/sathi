import '../../../core/storage/app_database.dart';

/// Money in and out of a set of bank entries.
class BankTotals {
  const BankTotals({this.spent = 0, this.received = 0, this.count = 0});
  final double spent;
  final double received;
  final int count;
  double get net => received - spent;
}

/// The bank name of an entry. Captured entries are saved as "Meezan: <alert text>".
String bankNameOf(Expense e) => e.note.isNotEmpty ? e.note.split(':').first.trim() : 'Bank';

/// Totals for [entries]. If [bank] is given, only that bank counts.
BankTotals bankTotals(Iterable<Expense> entries, {String? bank}) {
  var spent = 0.0;
  var received = 0.0;
  var count = 0;
  for (final e in entries) {
    if (bank != null && bankNameOf(e) != bank) continue;
    count++;
    if (e.type == 'income') {
      received += e.amount;
    } else {
      spent += e.amount;
    }
  }
  return BankTotals(spent: spent, received: received, count: count);
}

/// Month totals for a statement, oldest month first. Key is `yyyy-MM`.
Map<String, BankTotals> bankMonthlyTotals(Iterable<Expense> entries) {
  final byMonth = <String, List<Expense>>{};
  for (final e in entries) {
    final key = e.date.length >= 7 ? e.date.substring(0, 7) : e.date;
    byMonth.putIfAbsent(key, () => []).add(e);
  }
  final keys = byMonth.keys.toList()..sort();
  return {for (final k in keys) k: bankTotals(byMonth[k]!)};
}

/// The first day of the period that covers the last [months] calendar months, this one
/// included ("last 6 months" on 15 Dec is 1 Jul to 15 Dec).
DateTime statementStart(DateTime today, int months) => DateTime(today.year, today.month - (months - 1));

String _two(int n) => n.toString().padLeft(2, '0');

/// `yyyy-MM-dd`, the way entries store their date.
String statementDateKey(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';
