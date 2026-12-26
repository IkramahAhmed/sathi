import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/features/visa/domain/work_week.dart';
import 'package:saathi/features/visa/presentation/visa_providers.dart';
import 'package:saathi/features/visa/presentation/visa_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/harness.dart';

Shift _shift(DateTime date, double hours, {String job = 'Cafe', int? cents}) =>
    Shift(id: '$date$job', date: date, job: job, minutes: (hours * 60).round(), centsPerHour: cents);

void main() {
  setUpAll(Harness.setUpAll);

  group('WorkWeek', () {
    int limit(DateTime day) => WorkWeek(day, const []).limitMinutes ~/ 60;

    test('knows the holiday dates', () {
      expect(isWorkHoliday(DateTime(2027, 5, 31)), isFalse);
      expect(isWorkHoliday(DateTime(2027, 6, 1)), isTrue);
      expect(isWorkHoliday(DateTime(2027, 9, 30)), isTrue);
      expect(isWorkHoliday(DateTime(2027, 10, 1)), isFalse);
      expect(isWorkHoliday(DateTime(2027, 12, 14)), isFalse);
      expect(isWorkHoliday(DateTime(2027, 12, 15)), isTrue);
      expect(isWorkHoliday(DateTime(2028, 1, 15)), isTrue);
      expect(isWorkHoliday(DateTime(2028, 1, 16)), isFalse);
    });

    test('gives 40 hours only when the whole week is in the holidays', () {
      expect(limit(DateTime(2027, 3, 10)), 20);
      expect(limit(DateTime(2027, 7, 14)), 40);
      expect(limit(DateTime(2027, 6, 2)), 20, reason: 'starts on 31 May');
      expect(limit(DateTime(2027, 12, 30)), 40, reason: 'crosses the new year');
    });

    test('adds all jobs from Monday to Sunday', () {
      final week = WorkWeek(DateTime(2027, 3, 10), [
        _shift(DateTime(2027, 3, 7), 8),
        _shift(DateTime(2027, 3, 8), 12, cents: 1415),
        _shift(DateTime(2027, 3, 14), 10, job: 'Shop'),
        _shift(DateTime(2027, 3, 15), 8),
      ]);
      expect(week.start, DateTime(2027, 3, 8));
      expect(week.usedMinutes, 22 * 60);
      expect(week.leftMinutes, -2 * 60);
      expect(week.payCents, 16980);
    });

    test('stays Monday to Sunday when the clocks change', () {
      final week = WorkWeek(DateTime(2027, 3, 28), const []);
      expect(week.days.map(dayKey), containsAllInOrder(['2027-03-22', '2027-03-28']));
    });

    test('reads and shows hours', () {
      expect(parseAmount('7,5'), 7.5);
      expect(parseAmount('0'), isNull);
      expect(parseAmount('abc'), isNull);
      expect(hoursText(450), '7.5');
      expect(hoursText(1200), '20');
      expect(hoursText(0), '0');
    });

    test('skips a saved entry it cannot read', () {
      expect(Shift.fromJson({'id': 'x', 'date': 'soon', 'job': 'Cafe', 'minutes': 60}), isNull);
      final back = Shift.fromJson(_shift(DateTime(2027, 3, 8), 7.5, cents: 1415).toJson())!;
      expect([dayKey(back.date), back.job, back.minutes, back.centsPerHour], ['2027-03-08', 'Cafe', 450, 1415]);
    });
  });

  group('VisaScreen', () {
    Future<Harness> pump(WidgetTester tester) =>
        Harness.pump(tester, home: const VisaScreen(), now: DateTime(2027, 3, 10, 12));

    testWidgets('warns before a shift goes over, and saves it', (tester) async {
      final harness = await pump(tester);
      await harness.container.read(shiftsProvider.notifier).add(_shift(DateTime(2027, 3, 8), 14));
      await Harness.settle(tester);
      expect(find.text('14 of 20 hours'), findsOneWidget);
      expect(find.text('You can work 6 more hours this week.'), findsOneWidget);

      await tester.tap(find.text('Add shift'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('visa-hours')), '6');
      await tester.pump();
      expect(find.text('This makes 20 of 20 hours that week.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('visa-hours')), '8');
      await tester.pump();
      expect(find.text('Careful: this makes 22 hours. The limit that week is 20.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('visa-job')), 'Shop');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('22 of 20 hours'), findsOneWidget);
      expect(find.text('You are 2 hours over the limit this week.'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('visa_shifts'), contains('Shop'));
    });

    testWidgets('deletes a shift and brings it back', (tester) async {
      final harness = await pump(tester);
      await harness.container.read(shiftsProvider.notifier).add(_shift(DateTime(2027, 3, 8), 14));
      await Harness.settle(tester);
      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('No shifts this week.'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('Cafe'), findsOneWidget);
    });

    testWidgets('moves between weeks', (tester) async {
      final harness = await pump(tester);
      await harness.container.read(shiftsProvider.notifier).add(_shift(DateTime(2027, 3, 8), 14));
      await Harness.settle(tester);
      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pump();
      expect(find.text('0 of 20 hours'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.chevron_left));
      await tester.pump();
      expect(find.text('14 of 20 hours'), findsOneWidget);
    });
  });
}
