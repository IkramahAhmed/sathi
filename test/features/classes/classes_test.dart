import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/app/providers.dart';
import 'package:saathi/features/classes/data/class_reminders.dart';
import 'package:saathi/features/classes/domain/class_plan.dart';
import 'package:saathi/features/classes/presentation/classes_providers.dart';
import 'package:saathi/features/classes/presentation/classes_screen.dart';
import 'package:saathi/features/prayer/data/datasources/adhan_calculator.dart';
import 'package:saathi/features/prayer/domain/entities/calc_method.dart';
import 'package:saathi/features/prayer/domain/entities/prayer_name.dart';
import 'package:saathi/features/prayer/domain/entities/prayer_settings.dart';
import 'package:saathi/features/prayer/domain/entities/prayer_window.dart';
import 'package:saathi/features/prayer/domain/usecases/schedule_upcoming_azans.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fakes.dart';
import '../../support/harness.dart';

final _dublin = PrayerSettings.defaults().copyWith(
  lat: 53.35,
  lng: -6.26,
  countryCode: 'IE',
  timezoneId: 'Europe/Dublin',
  cityName: 'Dublin',
  method: CalcMethod.muslimWorldLeague,
);

/// Monday 13 December 2027. Dhuhr is about 12:20, Hanafi Asr about 14:45,
/// Maghrib about 16:06 and Isha about 18:05.
final _monday = DateTime(2027, 12, 13);

int _at(int hour, [int minute = 0]) => hour * 60 + minute;

ClassSlot _class(int start, int end, {String name = 'Networks', int day = 1}) =>
    ClassSlot(id: '$name$day$start', name: name, weekday: day, start: start, end: end);

List<PrayerGap> _plan(ClassPlan plan, {DateTime? date, int now = 0, PrayerSettings? settings}) {
  final day = date ?? _monday;
  final s = settings ?? _dublin;
  const times = AdhanCalculator();
  return planPrayers(
    date: day,
    windows: prayerWindows(times.compute(day, s), times.compute(DateTime(day.year, day.month, day.day + 1), s)),
    timezoneId: s.timezoneId,
    plan: plan,
    now: now,
  );
}

void main() {
  setUpAll(Harness.setUpAll);

  group('planPrayers', () {
    test('finds the first gap that is long enough', () {
      final gaps = _plan(ClassPlan(classes: [
        _class(_at(9), _at(13)),
        _class(_at(14), _at(17), name: 'Databases'),
      ]));
      expect(gaps.map((g) => g.prayer), [PrayerName.dhuhr, PrayerName.asr, PrayerName.maghrib]);

      expect(gaps[0].status, PrayerGapStatus.free);
      expect([gaps[0].start, gaps[0].end, gaps[0].nextClass?.name], [_at(13), _at(14), 'Databases']);
      expect(gaps[1].status, PrayerGapStatus.none, reason: 'Asr is fully inside the second class');
      expect(gaps[2].status, PrayerGapStatus.free);
      expect(gaps[2].start, _at(17));
      expect(gaps[2].nextClass, isNull, reason: 'Isha ends it, not a class');
    });

    test('offers the longest gap when none is long enough', () {
      List<PrayerGap> plan(int need) => _plan(ClassPlan(needMinutes: need, classes: [
        _class(_at(9), _at(13)),
        _class(_at(13, 10), _at(16), name: 'Databases'),
      ]));
      expect(plan(15).first.status, PrayerGapStatus.short);
      expect([plan(15).first.start, plan(15).first.minutes], [_at(13), 10]);
      expect(plan(10).first.status, PrayerGapStatus.free);
    });

    test('ignores a gap too short to pray in', () {
      final gaps = _plan(ClassPlan(classes: [
        _class(_at(9), _at(13)),
        _class(_at(13, 4), _at(16), name: 'Databases'),
      ]));
      expect(gaps.first.status, PrayerGapStatus.none);
    });

    test('handles classes that overlap or are entered out of order', () {
      final gaps = _plan(ClassPlan(classes: [
        _class(_at(13), _at(14), name: 'Lab'),
        _class(_at(9), _at(14, 10)),
      ]));
      expect(gaps.single.start, _at(14, 10));
    });

    test('does not offer time that has gone', () {
      final plan = ClassPlan(classes: [_class(_at(9), _at(13)), _class(_at(14), _at(17))]);
      expect(_plan(plan, now: _at(13, 20)).first.start, _at(13, 20));
      expect(_plan(plan, now: _at(13, 50)).first.status, PrayerGapStatus.short);
      expect(_plan(plan, now: _at(15, 30)).first.status, PrayerGapStatus.over);
    });

    test('is empty with no classes, on holiday, and when no prayer clashes', () {
      final plan = ClassPlan(classes: [_class(_at(10), _at(12))]);
      expect(_plan(plan), isEmpty, reason: 'Dhuhr starts after 12:00');
      expect(_plan(plan, date: DateTime(2027, 12, 14)), isEmpty);
      final busy = ClassPlan(classes: [_class(_at(9), _at(17))]);
      expect(_plan(busy), isNotEmpty);
      expect(_plan(busy.copyWith(onHoliday: true)), isEmpty);
    });

    test('includes Isha, which can end after midnight, for an evening class', () {
      final summer = DateTime(2027, 9, 13);
      final gaps = _plan(ClassPlan(classes: [_class(_at(18), _at(22))]), date: summer);
      expect(gaps.last.prayer, PrayerName.isha);
      expect(gaps.last.status, PrayerGapStatus.free);
      expect(gaps.last.start, greaterThanOrEqualTo(_at(22)));
    });
  });

  group('saving', () {
    test('comes back the same', () {
      final plan = ClassPlan(
        classes: [_class(_at(9), _at(10, 30))],
        places: const ['Library'],
        needMinutes: 20,
        onHoliday: true,
      );
      final back = ClassPlan.decode(plan.encode());
      expect(back.encode(), plan.encode());
      expect(back.classes.single.end, _at(10, 30));
    });

    test('never fails on bad data', () {
      for (final bad in [null, '', '[]', '{"classes": 5}', 'nope']) {
        expect(ClassPlan.decode(bad).classes, isEmpty);
      }
      final some = ClassPlan.decode(
        '{"classes":[{"id":"a","name":"X","day":9,"start":1,"end":2},'
        '{"id":"b","name":"Y","day":2,"start":540,"end":600}],"places":[1,"Lab"],"need":15,"holiday":false}',
      );
      expect(some.classes.single.name, 'Y');
      expect(some.places, ['Lab']);
    });
  });

  group('morning warning', () {
    Future<List<(DateTime, String, int)>> schedule(ClassPlan? plan, {int maxPending = 140}) async {
      SharedPreferences.setMockInitialValues({if (plan != null) classPlanKey: plan.encode()});
      final prefs = await SharedPreferences.getInstance();
      final scheduler = RecordingScheduler();
      final report = await ScheduleUpcomingAzans(
        FakeSettingsRepository(_dublin),
        const AdhanCalculator(),
        scheduler,
        () => DateTime.utc(2027, 12, 12, 12),
        maxPending: maxPending,
        dailyReminder: (settings, day, next) => classReminderFor(prefs, settings, day, next),
      )();
      expect(report.valueOrNull, isNotNull);
      expect(scheduler.scheduled.length, lessThanOrEqualTo(maxPending));
      expect(scheduler.scheduled.map((a) => a.id).toSet().length, scheduler.scheduled.length);
      return [
        for (final a in scheduler.scheduled)
          if (a.id >= 80000 && a.id < 81000) (a.at.toUtc(), a.body, a.id),
      ];
    }

    test('comes one hour before the first class, only on a day with a problem', () async {
      final warnings = await schedule(ClassPlan(classes: [
        _class(_at(9), _at(13)),
        _class(_at(14), _at(17)),
        _class(_at(9), _at(11), day: 2),
      ]));
      final (at, body, _) = warnings.single;
      expect(at, DateTime.utc(2027, 12, 13, 8));
      expect(body, 'Asr: no free time between classes.');
    });

    test('is silent on holiday and when nothing is saved', () async {
      final busy = ClassPlan(classes: [_class(_at(9), _at(17))]);
      expect(await schedule(busy), hasLength(1));
      expect(await schedule(busy.copyWith(onHoliday: true)), isEmpty);
      expect(await schedule(null), isEmpty);
    });
  });

  group('ClassesScreen', () {
    // Monday 13:10, between the two classes most tests use.
    Future<Harness> pump(WidgetTester tester, {DateTime? now, PrayerSettings? settings, Size? size}) => Harness.pump(
      tester,
      home: const ClassesScreen(),
      now: now ?? DateTime.utc(2027, 12, 13, 13, 10),
      settings: settings ?? _dublin,
      size: size ?? const Size(420, 1800),
    );

    testWidgets('adds a class on two days and saves it', (tester) async {
      final harness = await pump(tester);
      expect(find.textContaining('Add your classes once'), findsOneWidget);

      await tester.tap(find.text('Add class'));
      await tester.pumpAndSettle();
      final save = find.widgetWithText(FilledButton, 'Save');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.enterText(find.byKey(const Key('class-name')), 'Networks');
      await tester.tap(find.text('Wed'));
      await tester.pump();
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(harness.container.read(classPlanProvider).classes.map((c) => c.weekday), [1, 3]);
      expect(find.text('9:00 AM – 10:00 AM'), findsOneWidget);
      expect(find.text('No prayer time falls during your classes.'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(classPlanKey), contains('Networks'));
    });

    testWidgets('shows when to pray today, and marks a prayed one', (tester) async {
      final harness = await pump(tester);
      await harness.container.read(classPlanProvider.notifier).addAll([
        _class(_at(9), _at(13)),
        _class(_at(14), _at(17), name: 'Databases'),
      ]);
      await Harness.settle(tester);
      expect(find.text('Pray now\n50 min free before Databases'), findsOneWidget);
      expect(find.text('No free time. Ask your lecturer for a short break.'), findsOneWidget);
      expect(find.textContaining('Pray at 5:00 PM'), findsOneWidget);

      await harness.container.read(prayerRepositoryProvider).setDone(_monday, PrayerName.dhuhr, done: true);
      await Harness.settle(tester);
      expect(find.text('Prayed'), findsOneWidget);
    });

    testWidgets('edits, deletes and brings back a class', (tester) async {
      final harness = await pump(tester);
      await harness.container.read(classPlanProvider.notifier).addAll([_class(_at(9), _at(13))]);
      await Harness.settle(tester);
      await tester.tap(find.text('Networks').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('class-name')), 'Security');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.text('Networks'), findsNothing);
      expect(find.text('Security'), findsNWidgets(2), reason: 'on the path and in the list');

      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Security'), findsNothing);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('Security'), findsNWidgets(2), reason: 'on the path and in the list');
    });

    testWidgets('holiday hides the plan, and a place can be added', (tester) async {
      final harness = await pump(tester);
      await harness.container.read(classPlanProvider.notifier).addAll([_class(_at(9), _at(17))]);
      await Harness.settle(tester);
      await tester.tap(find.text('Add place'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Library, room 2');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(InputChip, 'Library, room 2'), findsOneWidget);

      expect(find.text('Prayers during college'), findsOneWidget);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.text('Prayers during college'), findsNothing);
      expect(harness.container.read(classPlanProvider).onHoliday, isTrue);
    });

    for (final tag in ['en', 'en_PK', 'ur']) {
      testWidgets('fits a small phone in $tag', (tester) async {
        final harness = await pump(tester, settings: _dublin.copyWith(localeTag: tag), size: const Size(320, 2200));
        await harness.container.read(classPlanProvider.notifier).addAll([
          _class(_at(9), _at(13), name: 'Advanced Distributed Computer Systems'),
          _class(_at(14), _at(17), name: 'Advanced Distributed Computer Systems'),
        ]);
        await Harness.settle(tester);
        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
