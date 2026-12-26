import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:saathi/core/net/saved_download.dart';
import 'package:saathi/core/sync/sync_config.dart';
import 'package:saathi/features/news/data/news_repository.dart';
import 'package:saathi/features/news/presentation/article_screen.dart';
import 'package:saathi/features/news/presentation/news_providers.dart';
import 'package:saathi/features/news/presentation/news_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/harness.dart';

final _server = Uri.parse('https://api.example.dev');

String _body({String? date = '2026-12-26', List<Map<String, Object?>>? items}) => jsonEncode({
      'date': date,
      'items': items ??
          [
            {
              'rank': 1,
              'title': 'A new model is out',
              'url': 'https://a.com/model',
              'source': 'OpenAI',
              'topic': 'AI models',
              'summary': 'It is faster — and cheaper.',
              'publishedAt': '2026-12-26T02:00:00Z',
            },
            {
              'rank': 2,
              'title': 'Robots learn to fold',
              'url': 'https://b.com/robots',
              'source': 'Hacker News',
              'topic': null,
              'summary': null,
              'publishedAt': '2026-12-24T02:00:00Z',
            },
          ],
    });

http.Response _ok(String body) => http.Response.bytes(utf8.encode(body), 200);

Future<NewsRepository> _repository(MockClientHandler handler) async {
  final prefs = await SharedPreferences.getInstance();
  return NewsRepository(MockClient(handler), PrefsKeyValueStore(prefs), timeout: const Duration(seconds: 1));
}

void main() {
  setUpAll(Harness.setUpAll);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('NewsRepository', () {
    test('asks /v1/news without any key', () async {
      late http.Request seen;
      final repository = await _repository((r) async {
        seen = r;
        return _ok(_body());
      });
      final result = await repository.load(Uri.parse('https://api.example.dev/base/'));
      expect(seen.url.toString(), 'https://api.example.dev/base/v1/news?days=7');
      expect(seen.headers.keys, isNot(contains('authorization')));
      expect(result.savedCopy, isFalse);
      expect(result.list.items.first.summary, 'It is faster — and cheaper.');
    });

    test('skips stories without a title or a web link', () async {
      final repository = await _repository((_) async => _ok(_body(items: [
            {'title': 'Bad', 'url': 'javascript:alert(1)', 'source': 's'},
            {'title': '', 'url': 'https://a.com', 'source': 's'},
            {'title': 'Good', 'url': 'https://a.com/good'},
          ])));
      final items = (await repository.load(_server)).list.items;
      expect(items.single.title, 'Good');
      expect(items.single.source, 'a.com');
    });

    test('shows the saved list when the server fails', () async {
      var reply = _ok(_body());
      final repository = await _repository((_) async => reply);
      await repository.load(_server);
      for (final bad in [http.Response('', 500), http.Response('<html>', 200), http.Response('[]', 200)]) {
        reply = bad;
        final result = await repository.load(_server);
        expect(result.savedCopy, isTrue);
        expect(result.list.items, hasLength(2));
      }
    });

    test('fails when offline without a saved list', () async {
      final repository = await _repository((_) async => throw http.ClientException('offline'));
      await expectLater(repository.load(_server), throwsA(isA<DownloadException>()));
    });
  });

  group('NewsScreen', () {
    Future<List<Uri>> pump(WidgetTester tester, MockClientHandler handler) async {
      final opened = <Uri>[];
      await Harness.pump(
        tester,
        home: const NewsScreen(),
        now: DateTime.utc(2026, 12, 26, 5),
        overrides: [
          newsClientProvider.overrideWithValue(MockClient(handler)),
          openStoryProvider.overrideWithValue((url) async {
            opened.add(url);
            return true;
          }),
        ],
      );
      await Harness.settle(tester);
      return opened;
    }

    testWidgets('lists stories in order and opens one', (tester) async {
      final opened = await pump(tester, (_) async => _ok(_body()));
      expect(find.text('Tech news'), findsWidgets);
      expect(find.text('A new model is out'), findsOneWidget);
      expect(find.text('It is faster — and cheaper.'), findsOneWidget);
      expect(find.text('OpenAI · 3 h ago'), findsOneWidget);
      expect(find.text('AI models'), findsOneWidget);
      expect(find.text('Hacker News · 2 d ago'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('2 stories'), findsOneWidget);

      await tester.tap(find.text('Robots learn to fold'));
      await Harness.settle(tester);
      expect(find.byType(ArticleScreen), findsOneWidget);
      await tester.tap(find.text('Open original').last);
      await tester.pump();
      expect(opened, [Uri.parse('https://b.com/robots')]);
    });

    testWidgets('switches between days', (tester) async {
      Map<String, Object?> story(String title, String date) =>
          {'title': title, 'url': 'https://a.com/$title', 'source': 's', 'date': date};
      await pump(tester, (_) async => _ok(_body(items: [
            story('New', '2026-12-26'),
            story('Old', '2026-12-25'),
            story('Oldest', '2026-12-23'),
          ])));
      Future<void> go(String tooltip) async {
        await tester.tap(find.byTooltip(tooltip));
        await tester.pump();
      }

      expect((find.text('New').evaluate().length, find.text('Old').evaluate().length), (1, 0));
      await go('Older day');
      expect(find.text('Yesterday'), findsOneWidget);
      expect((find.text('New').evaluate().length, find.text('Old').evaluate().length), (0, 1));
      await go('Older day');
      expect(find.text('December 23'), findsOneWidget);
      expect(find.text('Oldest'), findsOneWidget);
      await go('Older day');
      expect(find.text('Oldest'), findsOneWidget, reason: 'there is no older day');
      await go('Newer day');
      await go('Newer day');
      expect(find.text('Today'), findsOneWidget);
    });

    testWidgets('shows an empty message before the first list', (tester) async {
      await pump(tester, (_) async => _ok(_body(date: null, items: [])));
      expect(find.text('No news yet. A new list arrives every morning.'), findsOneWidget);
    });

    testWidgets('offers to try again when offline', (tester) async {
      var online = false;
      await pump(tester, (_) async => online ? _ok(_body()) : throw http.ClientException('offline'));
      expect(find.text('Could not get the news. Check your internet and try again.'), findsOneWidget);
      online = true;
      await tester.tap(find.text('Try again'));
      await Harness.settle(tester);
      expect(find.text('A new model is out'), findsOneWidget);
    });

    testWidgets('needs no setup to reach the news server', (tester) async {
      final requests = <http.BaseRequest>[];
      await pump(tester, (request) async {
        requests.add(request);
        return _ok(_body());
      });
      expect(requests.single.url, newsServer.replace(path: '/v1/news', queryParameters: {'days': '7'}));
      expect(requests.single.headers.keys, isNot(contains('authorization')));
      expect(find.text('A new model is out'), findsOneWidget);
    });
  });
}
