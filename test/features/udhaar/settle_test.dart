import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/features/udhaar/domain/settle.dart';

void main() {
  test('a balance owed to you is settled by a received entry', () {
    final s = settlementFor(1500)!;
    expect(s.type, 'received');
    expect(s.amount, 1500);
  });

  test('a balance you owe is settled by a gave entry', () {
    final s = settlementFor(-324.5)!;
    expect(s.type, 'gave');
    expect(s.amount, 324.5);
  });

  test('a zero balance needs no entry', () {
    expect(settlementFor(0), isNull);
  });

  test('the new entry brings the balance to zero', () {
    for (final balance in [1500.0, -324.5]) {
      final s = settlementFor(balance)!;
      final after = balance + (s.type == 'gave' ? s.amount : -s.amount);
      expect(after, 0);
    }
  });
}
