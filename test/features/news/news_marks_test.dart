import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:saathi/app/router.dart';
import 'package:saathi/core/notifications/morning_reminder.dart';
import 'package:saathi/core/widgets/morning_reminder_sheet.dart';
import 'package:saathi/features/news/data/news_store.dart';
import 'package:saathi/features/news/data/offline_news.dart';
import 'package:saathi/features/news/domain/article.dart';
import 'package:saathi/features/news/domain/news.dart';
import 'package:saathi/features/news/domain/news_marks.dart';
import 'package:saathi/features/news/presentation/news_home_card.dart';
import 'package:saathi/features/news/presentation/news_providers.dart';
import 'package:saathi/features/news/presentation/news_screen.dart';
import 'package:saathi/features/prayer/domain/entities/prayer_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/harness.dart';

NewsItem _item(String title, {String date = '2026-12-28'}) =>
    NewsItem(title: title, url: Uri.parse('https://a.com/$title'), source: 'OpenAI', date: date, topic: 'AI models');

String _list(List<NewsItem> items) => jsonEncode({'date': '2026-12-28', 'items': items});

NewsStore _store() {
  final folder = Directory.systemTemp.createTempSync('saathi_marks');
  addTearDown(() => folder.deleteSync(recursive: true));
  return NewsStore(folder);
}

void main() {
  setUpAll(Harness.setUpAll);

  group('NewsMarks', () {
    test('stars, pins and reads come back the same', () {
      final marks = const NewsMarks()
          .withRead(_item('A'))
          .toggleStar(_item('B'))
          .toggleStar(_item('C'))
          .togglePin(_item('D'));
      final back = NewsMarks.decode(marks.encode());
      expect(back.encode(), marks.encode());
      expect(back.isRead(_item('A')), isTrue);
      expect(back.starred.map((i) => i.title), ['C', 'B']);
      expect(back.kept, {for (final x in 'BCD'.split('')) _item(x).url});
      expect(back.toggleStar(_item('C')).starred.single.title, 'B');
    });

    test('forgets the oldest read stories, and survives bad data', () {
      var marks = const NewsMarks();
      for (var i = 0; i < 601; i++) {
        marks = marks.withRead(_item('$i'));
      }
      expect(marks.read, hasLength(600));
      expect(marks.isRead(_item('0')), isFalse);
      expect(marks.isRead(_item('600')), isTrue);
      for (final bad in [null, '', '[]', '{"read":1}']) {
        expect(NewsMarks.decode(bad).read, isEmpty);
      }
    });

    test('a starred article stays on the phone after the story leaves the list', () async {
      final store = _store()
        ..writeList(_list([_item('New')]))
        ..writeArticle(_item('Starred').url, const [ArticleBlock(BlockKind.text, 'x')])
        ..writeArticle(_item('Old').url, const [ArticleBlock(BlockKind.text, 'x')]);
      await OfflineNews(
        MockClient((_) async => http.Response('', 403)),
        store,
        DateTime.now,
        alsoKeep: () => const NewsMarks().toggleStar(_item('Starred')).kept,
      ).refreshIfOld();
      expect(store.readArticle(_item('Starred').url), hasLength(1));
      expect(store.readArticle(_item('Old').url), isNull);
    });
  });

  test('the reminder comes at the next 7:30, every day', () {
    const at = 7 * 60 + 30;
    expect(nextDailyOccurrence(DateTime(2026, 12, 28, 6), at), DateTime(2026, 12, 28, 7, 30));
    expect(nextDailyOccurrence(DateTime(2026, 12, 28, 7, 30), at), DateTime(2026, 12, 29, 7, 30));
    expect(nextDailyOccurrence(DateTime(2026, 12, 31, 20), at), DateTime(2027, 1, 1, 7, 30));
    expect(MorningReminder.fromPayload('{"morning":"news"}'), MorningReminder.news);
    expect(MorningReminder.fromPayload('{"morning":"term","exact":true}'), MorningReminder.term);
    for (final other in [null, '', 'x', '{"type":"weekly_review"}', '[]']) {
      expect(MorningReminder.fromPayload(other), isNull);
    }
  });

  group('screens', () {
    var applied = 0;

    Future<Harness> pump(WidgetTester tester, Widget home, {NewsStore? store, String tag = 'en', Size? size, Future<void> Function(NewsItem)? share, List<GoRoute> extraRoutes = const []}) async {
      applied = 0;
      final harness = await Harness.pump(
        tester,
        home: home,
        extraRoutes: extraRoutes,
        now: DateTime.utc(2026, 12, 28, 5),
        size: size ?? const Size(420, 1800),
        settings: PrayerSettings.defaults().copyWith(localeTag: tag),
        overrides: [
          newsClientProvider.overrideWithValue(MockClient((_) async => throw http.ClientException('offline'))),
          newsStoreProvider.overrideWith((ref) => store),
          if (share != null) shareStoryProvider.overrideWithValue(share),
          applyMorningReminderProvider.overrideWithValue((_, _, _, {onlyIfChanged = false}) async => applied++),
        ],
      );
      await Harness.settle(tester);
      return harness;
    }

    NewsStore stored() => _store()
      ..writeList(_list([_item('First'), _item('Second'), _item('Third'), _item('Fourth'), _item('Older', date: '2026-12-27')]));

    testWidgets('opening a story marks it read, and Unread hides it', (tester) async {
      final harness = await pump(tester, const NewsScreen(), store: stored());
      expect(find.text('4 stories · 4 unread'), findsOneWidget);
      await tester.tap(find.text('First'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(harness.container.read(newsMarksProvider).isRead(_item('First')), isTrue);
      expect(find.text('4 stories · 3 unread'), findsOneWidget);
      expect(find.textContaining('Read · OpenAI'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Unread'));
      await tester.pumpAndSettle();
      expect(find.text('First'), findsNothing);
      expect(find.text('Second'), findsOneWidget);
    });

    testWidgets('Mark read and Share work on every card', (tester) async {
      final shared = <String>[];
      final harness = await pump(tester, const NewsScreen(), store: stored(), share: (item) async => shared.add(item.title));
      expect(find.text('Mark read'), findsNWidgets(4));
      expect(find.text('Share'), findsNWidgets(4));

      await tester.tap(find.text('Mark read').at(1));
      await tester.pumpAndSettle();
      expect(harness.container.read(newsMarksProvider).isRead(_item('Second')), isTrue);
      expect(find.text('4 stories · 3 unread'), findsOneWidget);
      expect(find.text('Original article'), findsNothing, reason: 'the story does not open');

      await tester.tap(find.byTooltip('Mark as unread'));
      await tester.pumpAndSettle();
      expect(harness.container.read(newsMarksProvider).isRead(_item('Second')), isFalse);

      await tester.tap(find.text('Share').at(2));
      await tester.pump();
      expect(shared, ['Third']);
    });

    testWidgets('a pinned story moves to the top on every day, and a star has its own list', (tester) async {
      await pump(tester, const NewsScreen(), store: stored());
      await tester.tap(find.byTooltip('Pin to top').at(2));
      await tester.pumpAndSettle();
      expect(find.text('Pinned'), findsOneWidget);
      expect(find.text('Third'), findsOneWidget, reason: 'not shown twice');
      expect(tester.getTopLeft(find.text('Third')).dy, lessThan(tester.getTopLeft(find.text('First')).dy));
      await tester.tap(find.byTooltip('Older day'));
      await tester.pumpAndSettle();
      expect(find.text('Third'), findsOneWidget);
      await tester.tap(find.byTooltip('Newer day'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ChoiceChip, 'Starred'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No starred stories yet'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Star').at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Starred'));
      await tester.pumpAndSettle();
      expect(find.text('First'), findsOneWidget);
      expect(find.text('Second'), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(newsMarksKey), contains('First'));
    });

    testWidgets('the bell turns the morning notification off', (tester) async {
      await pump(tester, const NewsScreen(), store: stored());
      await tester.tap(find.byTooltip('Morning notification'));
      await tester.pumpAndSettle();
      expect(find.text('7:30 AM'), findsOneWidget);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(applied, 1);
      expect(MorningReminder.news.load(await SharedPreferences.getInstance()).enabled, isFalse);
    });

    testWidgets('the Home card shows three unread stories of the newest day', (tester) async {
      final harness = await pump(tester, const Scaffold(body: NewsHomeCard()), store: stored());
      expect(find.text('4 unread'), findsOneWidget);
      expect(find.text('Third'), findsOneWidget);
      expect(find.text('Fourth'), findsNothing);
      final marks = harness.container.read(newsMarksProvider.notifier);
      await marks.markRead(_item('First'));
      await tester.pump();
      expect(find.text('First'), findsNothing);
      expect(find.text('Fourth'), findsOneWidget);
      for (final title in ['Second', 'Third', 'Fourth']) {
        await marks.markRead(_item(title));
      }
      await tester.pump();
      expect(find.text('You have read everything here.'), findsOneWidget);
    });

    testWidgets('a tap on the title of the Home card opens the news', (tester) async {
      await pump(
        tester,
        const Scaffold(body: NewsHomeCard()),
        store: stored(),
        extraRoutes: [GoRoute(path: Routes.news, builder: (_, _) => const Text('NEWS PAGE'))],
      );
      await tester.tap(find.text('Tech news'));
      await tester.pumpAndSettle();
      expect(find.text('NEWS PAGE'), findsOneWidget);
    });

    testWidgets('the Home card invites when nothing is saved', (tester) async {
      await pump(tester, const Scaffold(body: NewsHomeCard()));
      expect(find.text('Tap to get the latest news.'), findsOneWidget);
    });

    for (final tag in ['en', 'en_PK', 'ur']) {
      testWidgets('fits a small phone in $tag', (tester) async {
        await pump(tester, const NewsScreen(), store: stored(), tag: tag, size: const Size(320, 1800));
        expect(tester.takeException(), isNull);
      });
    }
  });
}
