import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/app/providers.dart';
import 'package:saathi/features/prayer/domain/entities/prayer_name.dart';
import 'package:saathi/features/prayer/presentation/providers/tracker_providers.dart';
import 'package:saathi/features/prayer/presentation/widgets/missed_days_card.dart';

import '../../../support/harness.dart';

void main() {
  setUpAll(Harness.setUpAll);

  // Monday 2026-10-12, 15:00 in Karachi.
  final now = DateTime.utc(2026, 10, 12, 10);
  final all = PrayerName.obligatory.map((p) => p.name).toList();

  Future<Harness> pump(
    WidgetTester tester, {
    required DateTime trackingFrom,
    Map<String, List<String>> ticked = const {},
  }) async {
    final h = await Harness.pump(
      tester,
      home: const Scaffold(body: SingleChildScrollView(child: MissedDaysCard())),
      now: now,
      size: const Size(420, 2200),
    );
    await h.container.read(trackingStartStoreProvider).write(trackingFrom);
    h.container.invalidate(trackingStartProvider);
    for (final e in ticked.entries) {
      for (final p in e.value) {
        await h.db.prayerLogsDao.markDone(e.key, p, DateTime.utc(2026, 10, 1));
      }
    }
    await Harness.settle(tester);
    return h;
  }

  testWidgets('shows only the days with prayers not ticked, and only the missing prayers', (tester) async {
    await pump(
      tester,
      trackingFrom: DateTime(2026, 10, 1),
      ticked: {
        '2026-10-11': all, // complete
        '2026-10-10': all.where((p) => p != 'isha').toList(), // Isha missing
      },
    );
    expect(find.byKey(const ValueKey('missed-day-2026-10-11')), findsNothing);
    expect(find.byKey(const ValueKey('missed-day-2026-10-10')), findsOneWidget);
    expect(find.byKey(const ValueKey('missed-2026-10-10-isha')), findsOneWidget);
    expect(find.byKey(const ValueKey('missed-2026-10-10-fajr')), findsNothing);
    // Older days are listed too, up to a week back.
    expect(find.byKey(const ValueKey('missed-day-2026-10-05')), findsOneWidget);
    expect(find.byKey(const ValueKey('missed-day-2026-10-04')), findsNothing);
    expect(find.byKey(const ValueKey('missed-whole-month')), findsOneWidget);
  });

  testWidgets('does not count days before tracking began', (tester) async {
    await pump(tester, trackingFrom: DateTime(2026, 10, 10));
    expect(find.byKey(const ValueKey('missed-day-2026-10-11')), findsOneWidget);
    expect(find.byKey(const ValueKey('missed-day-2026-10-10')), findsOneWidget);
    expect(find.byKey(const ValueKey('missed-day-2026-10-09')), findsNothing);
  });

  testWidgets('shows nothing when every recent day is complete', (tester) async {
    await pump(
      tester,
      trackingFrom: DateTime(2026, 10, 1),
      ticked: {for (var d = 5; d <= 11; d++) '2026-10-${d.toString().padLeft(2, '0')}': all},
    );
    expect(find.byType(ActionChip), findsNothing);
    expect(find.text('Missed days'), findsNothing);
  });

  testWidgets('tapping a prayer ticks it for that day and it disappears', (tester) async {
    final h = await pump(
      tester,
      trackingFrom: DateTime(2026, 10, 1),
      ticked: {
        for (var d = 5; d <= 11; d++)
          '2026-10-${d.toString().padLeft(2, '0')}': d == 9 ? all.where((p) => p != 'isha').toList() : all,
      },
    );
    expect(find.byKey(const ValueKey('missed-2026-10-09-isha')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('missed-2026-10-09-isha')));
    await Harness.settle(tester);
    expect(find.byKey(const ValueKey('missed-2026-10-09-isha')), findsNothing);
    expect(await h.db.prayerLogsDao.doneFor('2026-10-09'), contains('isha'));
  });
}
