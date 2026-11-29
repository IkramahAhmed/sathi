import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/app/providers.dart';
import 'package:saathi/core/storage/app_database.dart';
import 'package:saathi/features/khata/presentation/providers/khata_providers.dart';

void main() {
  test('bank payments never count in the month totals', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final now = DateTime.utc(2026, 11, 20);
    for (final source in ['manual', 'bank', 'vault']) {
      await db.expensesDao.add(ExpensesCompanion.insert(
        amount: source == 'manual' ? 100 : 900,
        category: 'food',
        date: '2026-11-20',
        source: Value(source),
        createdAt: now,
      ));
    }

    final container = ProviderContainer(overrides: [appDatabaseProvider.overrideWithValue(db)]);
    addTearDown(container.dispose);

    final sub = container.listen(monthSpendingProvider((2026, 11)), (_, __) {});
    addTearDown(sub.close);
    final rows = await container.read(monthSpendingProvider((2026, 11)).future);

    expect(rows.map((e) => e.source), ['manual']);
    expect(rows.single.amount, 100);
  });
}
