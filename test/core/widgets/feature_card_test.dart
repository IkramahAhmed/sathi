import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/app/theme.dart';
import 'package:saathi/core/widgets/feature_card.dart';

void main() {
  test('every sign fits its box and no two look the same', () {
    final sizes = <String>{};
    for (final sign in FeatureSign.values) {
      final box = sign.path.getBounds();
      expect(box.longestSide, closeTo(1, 0.01), reason: sign.name);
      expect(box.center.distance, lessThan(0.01), reason: sign.name);
      final length = sign.path.computeMetrics().fold(0.0, (sum, m) => sum + m.length);
      sizes.add('${box.width.toStringAsFixed(2)} ${box.height.toStringAsFixed(2)} ${length.toStringAsFixed(2)}');
    }
    expect(sizes, hasLength(FeatureSign.values.length));
  });

  testWidgets('shows its name, note and content, and the title row opens the feature', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: FeatureCard(
            sign: FeatureSign.tasks,
            title: 'Tasks',
            note: 'Overdue (1)',
            onTap: () => opened++,
            child: const Text('Call the bank'),
          ),
        ),
      ),
    );
    expect(find.text('Overdue (1)'), findsOneWidget);
    await tester.tap(find.text('Call the bank'));
    expect(opened, 0);
    await tester.tap(find.text('Tasks'));
    expect(opened, 1);
  });
}
