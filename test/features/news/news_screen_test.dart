import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:saathi/core/net/saved_download.dart';
import 'package:saathi/features/news/data/news_repository.dart';
import 'package:saathi/features/news/data/news_store.dart';
import 'package:saathi/features/news/data/offline_news.dart';
import 'package:saathi/features/news/domain/article.dart';
import 'package:saathi/features/news/presentation/article_screen.dart';
import 'package:saathi/features/news/presentation/news_providers.dart';
import 'package:saathi/features/news/presentation/news_screen.dart';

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

/// A store in a new empty folder.
NewsStore _store() {
  final folder = Directory.systemTemp.createTempSync('saathi_news');
  addTearDown(() => folder.deleteSync(recursive: true));
  return NewsStore(folder);
}

NewsRepository _repository(MockClientHandler handler) =>
    NewsRepository(MockClient(handler), _store(), timeout: const Duration(seconds: 1));

void main() {
  setUpAll(Harness.setUpAll);

  group('NewsRepository', () {
    test('asks /v1/news without any key', () async {
      late http.Request seen;
      final repository = _repository((r) async {
        seen = r;
        return _ok(_body());
      });
      final result = await repository.fetch(Uri.parse('https://api.example.dev/base/'));
      expect(seen.url.toString(), 'https://api.example.dev/base/v1/news?days=7');
      expect(seen.headers.keys, isNot(contains('authorization')));
      expect(result.items.first.summary, 'It is faster — and cheaper.');
    });

    test('skips stories without a title or a web link', () async {
      final repository = _repository((_) async => _ok(_body(items: [
            {'title': 'Bad', 'url': 'javascript:alert(1)', 'source': 's'},
            {'title': '', 'url': 'https://a.com', 'source': 's'},
            {'title': 'Good', 'url': 'https://a.com/good'},
          ])));
      final items = (await repository.fetch(_server)).items;
      expect(items.single.title, 'Good');
      expect(items.single.source, 'a.com');
    });

    test('keeps the saved list when the server fails or has nothing', () async {
      var reply = _ok(_body());
      final repository = _repository((_) async => reply);
      await repository.fetch(_server);
      for (final bad in [http.Response('', 500), http.Response('<html>', 200), http.Response('[]', 200)]) {
        reply = bad;
        await expectLater(repository.fetch(_server), throwsA(isA<DownloadException>()));
        expect(repository.saved()!.items, hasLength(2));
      }
      reply = _ok(_body(items: []));
      expect((await repository.fetch(_server)).items, isEmpty);
      expect(repository.saved()!.items, hasLength(2));
    });

    test('fails when offline without a saved list', () async {
      final repository = _repository((_) async => throw http.ClientException('offline'));
      await expectLater(repository.fetch(_server), throwsA(isA<DownloadException>()));
      expect(repository.saved(), isNull);
    });
  });

  group('OfflineNews', () {
    final page = '<article>${'<p>${'A real sentence of the story. ' * 10}</p>' * 3}</article>';
    final a = Uri.parse('https://a.com/model');
    final b = Uri.parse('https://b.com/robots');

    test('saves the list and every article, once', () async {
      final asked = <String>[];
      final store = _store();
      final news = OfflineNews(MockClient((r) async {
        asked.add(r.url.host);
        if (r.url.path == '/v1/news') return _ok(_body());
        if (r.url.host == 'b.com') return http.Response('no', 403);
        return http.Response(page, 200, headers: {'content-type': 'text/html'});
      }), store, DateTime.now);
      await news.refreshIfOld();
      expect(NewsRepository(MockClient((_) async => http.Response('', 500)), store).saved()!.items, hasLength(2));
      expect(store.readArticle(a), hasLength(3));
      expect(store.readArticle(a)!.first.kind, BlockKind.text);
      expect(store.readArticle(b), isEmpty, reason: 'the site said no');

      asked.clear();
      await news.refreshIfOld();
      expect(asked, isEmpty, reason: 'everything is saved and still fresh');
    });

    test('asks again when the list is old, and drops articles that left it', () async {
      final store = _store()
        ..writeList(_body())
        ..writeArticle(a, const [])
        ..writeArticle(b, const [ArticleBlock(BlockKind.text, 'x')]);
      final news = OfflineNews(
        MockClient((r) async => _ok(_body(items: [{'title': 'Only', 'url': '$b', 'source': 's'}]))),
        store,
        () => DateTime.now().add(const Duration(hours: 3)),
      );
      await news.refreshIfOld();
      expect(store.readArticle(a), isNull);
      expect(store.readArticle(b), hasLength(1));
    });

    test('offline changes nothing, and a failed article is tried again', () async {
      final store = _store();
      await OfflineNews(MockClient((_) async => throw http.ClientException('offline')), store, DateTime.now).refreshIfOld();
      expect(store.savedAt, isNull);
      store.writeList(_body());
      await OfflineNews(MockClient((_) async => throw http.ClientException('offline')), store, DateTime.now).refreshIfOld();
      expect(store.readArticle(a), isNull);
      expect(store.readList(), isNotNull);
    });
  });

  group('NewsScreen', () {
    Future<List<Uri>> pump(WidgetTester tester, MockClientHandler handler, {NewsStore? store}) async {
      final opened = <Uri>[];
      await Harness.pump(
        tester,
        home: const NewsScreen(),
        now: DateTime.utc(2026, 12, 26, 5),
        overrides: [
          newsClientProvider.overrideWithValue(MockClient(handler)),
          newsStoreProvider.overrideWith((ref) => store),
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
      expect(find.text('2 stories · 2 unread'), findsOneWidget);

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
            story('Newest', '2026-12-26'),
            story('Old', '2026-12-25'),
            story('Oldest', '2026-12-23'),
          ])));
      Future<void> go(String tooltip) async {
        await tester.tap(find.byTooltip(tooltip));
        await tester.pump();
      }

      expect((find.text('Newest').evaluate().length, find.text('Old').evaluate().length), (1, 0));
      await go('Older day');
      expect(find.text('Yesterday'), findsOneWidget);
      expect((find.text('Newest').evaluate().length, find.text('Old').evaluate().length), (0, 1));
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

    testWidgets('shows saved cards at once, before a slow server answers', (tester) async {
      final store = _store()..writeList(_body());
      final answer = Completer<http.Response>();
      await pump(tester, (r) => r.url.path == '/v1/news' ? answer.future : throw http.ClientException('x'), store: store);
      expect(find.text('A new model is out'), findsOneWidget);
      expect(find.textContaining('Could not update'), findsNothing);

      answer.complete(_ok(_body(items: [
        {'title': 'Fresh story', 'url': 'https://a.com/fresh', 'source': 's'},
      ])));
      await Harness.settle(tester);
      expect(find.text('Fresh story'), findsOneWidget);
      expect(find.text('A new model is out'), findsNothing);
    });

    testWidgets('offline, opens cards and a saved article, and explains one that is not saved', (tester) async {
      final store = _store()
        ..writeList(_body())
        ..writeArticle(Uri.parse('https://a.com/model'), const [ArticleBlock(BlockKind.text, 'The whole story.')]);
      await pump(tester, (_) async => throw http.ClientException('offline'), store: store);
      expect(find.textContaining('Could not update. News saved'), findsOneWidget);

      await tester.tap(find.text('A new model is out'));
      await tester.pumpAndSettle();
      expect(find.text('The whole story.'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Robots learn to fold'));
      await tester.pumpAndSettle();
      expect(find.textContaining('not on your phone yet'), findsOneWidget);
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
