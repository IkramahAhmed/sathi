import 'package:flutter/material.dart' hide Step;
import 'package:flutter_test/flutter_test.dart';
import 'package:saathi/core/notifications/morning_reminder.dart';
import 'package:saathi/core/widgets/morning_reminder_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:saathi/app/providers.dart';
import 'package:saathi/features/terms/domain/all_terms.dart';
import 'package:saathi/features/terms/domain/devops_terms.dart';
import 'package:saathi/features/terms/domain/learning.dart';
import 'package:saathi/features/terms/presentation/terms_providers.dart';
import 'package:saathi/features/terms/presentation/terms_screen.dart';

import '../../support/harness.dart';

DateTime _day(int n) => DateTime(2026, 12, 26 + n, 9);

/// Titles handed to the notification scheduler.
final sent = <String?>[];

void main() {
  setUpAll(Harness.setUpAll);

  for (final track in TermTrack.values) {
    test('every ${track.label} term has a unique name, full text and three different options', () {
      final terms = track.terms;
      expect({for (final t in terms) t.name}, hasLength(terms.length));
      for (final t in terms) {
        expect({t.right, t.wrong.$1, t.wrong.$2}, hasLength(3), reason: t.name);
        expect([t.meaning, t.example, t.right, t.wrong.$1, t.wrong.$2].every((s) => s.trim().isNotEmpty), isTrue);
      }
      expect(terms.map((t) => t.group.index), orderedEquals(terms.map((t) => t.group.index).toList()..sort()));
      // Otherwise the longest option gives the answer away.
      final longest = terms.where((t) => t.right.length > t.wrong.$1.length && t.right.length > t.wrong.$2.length);
      expect(longest.length, lessThan(terms.length / 3));
    });
  }

  test('the right option is not always in the same place', () {
    final places = {for (final t in allTerms) optionsFor(t, _day(0)).indexOf(t.right)};
    expect(places, {0, 1, 2});
    expect(optionsFor(allTerms[3], _day(0)), optionsFor(allTerms[3], _day(0)));
  });

  group('Learning', () {
    final first = allTerms.first;

    test('gives one new term a day', () {
      var learning = const Learning();
      expect(learning.next(allTerms, _day(0))!.term, first);
      learning = learning.answered(first, _day(0), firstTry: true);
      expect(learning.next(allTerms, _day(0)), isNull);
      final tomorrow = learning.next(allTerms, _day(1))!;
      expect((tomorrow.term, tomorrow.isNew), (first, false), reason: 'the review comes first');
      learning = learning.answered(first, _day(1), firstTry: true);
      final then = learning.next(allTerms, _day(1))!;
      expect((then.term, then.isNew), (allTerms[1], true));
    });

    test('brings a term back after 1, 3, 7, 14 and 30 days, and sooner after a mistake', () {
      var learning = const Learning().answered(first, _day(0), firstTry: true);
      var day = 0;
      int wait() => learning.progress[first.name]!.due - dayNumber(_day(day));
      final waits = [wait()];
      for (var i = 0; i < 5; i++) {
        day += wait();
        learning = learning.answered(first, _day(day), firstTry: true);
        waits.add(wait());
      }
      expect(waits, [1, 3, 7, 14, 30, 30]);
      expect(learning.points, 60);
      learning = learning.answered(first, _day(day), firstTry: false);
      expect((wait(), learning.points), (1, 65));
    });

    test('asks at most five old terms a day, then teaches the new one', () {
      var learning = const Learning();
      for (var i = 0; i < 8; i++) {
        learning = learning.answered(allTerms[i], _day(0), firstTry: true);
      }
      for (var i = 0; i < 5; i++) {
        final step = learning.next(allTerms, _day(9))!;
        expect(step.isNew, isFalse);
        learning = learning.answered(step.term, _day(9), firstTry: true);
      }
      expect(learning.next(allTerms, _day(9))!.isNew, isTrue);
    });

    test('finishes when every term is learned and none is due', () {
      var learning = const Learning();
      for (final t in allTerms) {
        learning = learning.answered(t, _day(0), firstTry: true);
      }
      expect(learning.next(allTerms, _day(0)), isNull);
    });
  });

  group('TermsScreen', () {
    /// Opens the screen with this text already saved, and returns the saved text on demand.
    Future<String? Function()> pump(WidgetTester tester, {int day = 0, String? saved}) async {
      final harness = await Harness.pump(tester, home: const TermsScreen(), now: _day(day), overrides: [
        applyMorningReminderProvider.overrideWithValue((_, reminder, text, {onlyIfChanged = false}) async {
          sent.add(text?.title);
        }),
      ]);
      final prefs = harness.container.read(sharedPreferencesProvider);
      if (saved != null) {
        await prefs.setString('ai_terms', saved);
        harness.container.invalidate(learningProvider);
      }
      await Harness.settle(tester);
      return () => prefs.getString('ai_terms');
    }

    testWidgets('after a right answer the morning notification moves to the next term', (tester) async {
      sent.clear();
      await pump(tester);
      await tester.tap(find.text('Take the quiz'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(allTerms.first.right));
      await tester.pumpAndSettle();
      expect(sent, ['AI term: ${allTerms[1].name}']);
    });

    testWidgets('DevOps has its own progress and notification, and leaves AI alone', (tester) async {
      sent.clear();
      await pump(tester, saved: '{"points":10,"progress":{"Model":[0,1,1]}}');
      await tester.tap(find.text('DevOps'));
      await tester.pumpAndSettle();
      expect(find.text('0 of ${devopsTerms.length} learned · 0 points'), findsOneWidget);
      await tester.tap(find.text('Take the quiz'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(devopsTerms.first.right));
      await tester.pumpAndSettle();
      expect(sent, ['DevOps term: ${devopsTerms[1].name}']);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('devops_terms'), contains('"DevOps"'));
      expect(prefs.getString('ai_terms'), '{"points":10,"progress":{"Model":[0,1,1]}}');
      await tester.tap(find.text('AI'));
      await tester.pumpAndSettle();
      expect(find.textContaining('1 of ${allTerms.length} learned · 10 points'), findsOneWidget);
    });

    testWidgets('the bell turns the term notification off', (tester) async {
      sent.clear();
      await pump(tester);
      await tester.tap(find.byTooltip('Morning notification'));
      await tester.pumpAndSettle();
      expect(find.text('8:00 AM'), findsOneWidget);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(sent, ['AI term: ${allTerms.first.name}']);
      expect(MorningReminder.term.load(await SharedPreferences.getInstance()).enabled, isFalse);
    });

    testWidgets('does not go on until the answer is right', (tester) async {
      final term = allTerms.first;
      await pump(tester);
      expect(find.text(term.meaning), findsOneWidget);
      await tester.tap(find.text('Take the quiz'));
      await Harness.settle(tester);
      expect(find.text(term.meaning), findsNothing, reason: 'the answer is hidden');

      await tester.tap(find.text(term.wrong.$1));
      await Harness.settle(tester);
      expect(find.text('Not yet. Read it again, then try once more.'), findsOneWidget);
      expect(find.text(term.meaning), findsOneWidget);
      expect(find.text('Continue'), findsNothing);

      await tester.tap(find.text(term.right));
      await Harness.settle(tester);
      expect(find.text('Right! +5 points'), findsOneWidget);
      await tester.tap(find.text('Continue'));
      await Harness.settle(tester);
      expect(find.text('Done for today'), findsOneWidget);
      expect(find.text('1 of ${allTerms.length} learned · 5 points'), findsOneWidget);
      expect(find.text(term.name), findsOneWidget);
    });

    testWidgets('remembers progress and starts the next day with a review', (tester) async {
      final term = allTerms.first;
      final saved = await pump(tester);
      await tester.tap(find.text('Take the quiz'));
      await Harness.settle(tester);
      await tester.tap(find.text(term.right));
      await Harness.settle(tester);
      expect(find.text('Right! +10 points'), findsOneWidget);

      final text = saved();
      await tester.pumpWidget(const SizedBox());
      await pump(tester, day: 1, saved: text);
      expect(find.text('Quick review'), findsOneWidget);
      expect(find.widgetWithText(ExpansionTile, term.name), findsNothing, reason: 'its answer stays hidden');
      await tester.tap(find.text(term.right));
      await Harness.settle(tester);
      await tester.tap(find.text('Continue'));
      await Harness.settle(tester);
      expect(find.text(allTerms[1].meaning), findsOneWidget);
    });

    testWidgets('unreadable saved progress starts again instead of crashing', (tester) async {
      await pump(tester, saved: '{"points":"x"}');
      expect(find.text('Take the quiz'), findsOneWidget);
    });
  });

  test('the next term is the first one not learned, and none at the end', () {
    var learning = const Learning();
    expect(learning.upcoming(allTerms), allTerms.first);
    for (final term in allTerms) {
      learning = learning.answered(term, DateTime(2026, 12, 28), firstTry: true);
    }
    expect(learning.upcoming(allTerms), isNull);
  });
}
