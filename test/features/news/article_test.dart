import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:saathi/core/net/saved_download.dart';
import 'package:saathi/features/news/data/article_repository.dart';
import 'package:saathi/features/news/domain/article.dart';
import 'package:saathi/features/news/domain/news.dart';
import 'package:saathi/features/news/presentation/article_screen.dart';
import 'package:saathi/features/news/presentation/news_providers.dart';

import '../../support/harness.dart';

final _long = 'This sentence is part of the story — and it is long enough. ' * 5;
final _page = '''
<html><head><title>x</title><script>var a = "<p>no</p>";</script></head><body>
<nav><p>Menu words that are long enough to look like a real paragraph here</p></nav>
<div class="layout"><article><h1>Title</h1>
<div class="body"><p>First. $_long</p><h2>What changed</h2><ul><li>One &amp; two</li></ul>
<blockquote><p>A quote.</p></blockquote><pre>a = 1
b = 2</pre><p>Last. $_long</p><p><a href="/x">Read more about something else entirely here</a></p><h2>Related</h2></div></article>
<div class="side"><p>Subscribe to our newsletter, it is really very good and free</p></div></div>
<footer><p>Copyright words that are long enough to look like a paragraph</p></footer></body></html>''';

final _item = NewsItem(
  title: 'A new model is out',
  url: Uri.parse('https://www.a.com/model'),
  source: 'OpenAI',
  summary: 'The short version.',
);

void main() {
  setUpAll(Harness.setUpAll);

  group('readArticle', () {
    test('keeps the whole article in order and leaves the rest of the page out', () {
      final blocks = readArticle(utf8.encode(_page), charset: 'utf-8');
      expect(blocks.map((b) => b.kind), [
        BlockKind.text, BlockKind.heading, BlockKind.bullet, BlockKind.quote, BlockKind.code, BlockKind.text,
      ]);
      expect(blocks.first.text, 'First. ${_long.trim()}');
      expect(blocks[2].text, 'One & two');
      expect(blocks[4].text, 'a = 1\nb = 2');
      expect(blocks.last.text, startsWith('Last.'));
    });

    test('finds nothing in a notice, an empty page or a broken one', () {
      for (final page in ['', '<p>Please enable JavaScript and cookies to continue reading</p>', '<<<p']) {
        expect(readArticle(utf8.encode(page)), isEmpty);
      }
    });
  });

  test('a site that says no or sends another file gives no article', () async {
    for (final reply in <MockClientHandler>[
      (_) async => http.Response(_page, 403, headers: {'content-type': 'text/html; charset=utf-8'}),
      (_) async => http.Response('%PDF', 200, headers: {'content-type': 'application/pdf'}),
    ]) {
      expect(await ArticleRepository(MockClient(reply)).load(_item.url), isEmpty);
    }
    for (final reply in <MockClientHandler>[
      (_) async => http.Response('', 503),
      (_) async => throw http.ClientException('offline'),
    ]) {
      await expectLater(ArticleRepository(MockClient(reply)).load(_item.url), throwsA(isA<DownloadException>()));
    }
  });

  group('ArticleScreen', () {
    Future<List<Uri>> pump(WidgetTester tester, List<ArticleBlock> blocks) async {
      final opened = <Uri>[];
      await Harness.pump(
        tester,
        home: ArticleScreen(item: _item),
        now: DateTime.utc(2026, 12, 26, 5),
        overrides: [
          articleProvider(_item.url).overrideWith((ref) async => blocks),
          openStoryProvider.overrideWithValue((url) async {
            opened.add(url);
            return true;
          }),
        ],
      );
      await Harness.settle(tester);
      return opened;
    }

    testWidgets('shows the article and opens the original', (tester) async {
      final opened = await pump(tester, const [ArticleBlock(BlockKind.text, 'The whole story.')]);
      expect(find.text('A new model is out'), findsOneWidget);
      expect(find.text('OpenAI · a.com'), findsOneWidget);
      expect(find.text('The whole story.'), findsOneWidget);
      await tester.tap(find.text('Open original').first);
      await tester.pump();
      expect(opened, [_item.url]);
    });

    testWidgets('shows the summary when the site blocks apps', (tester) async {
      await pump(tester, const []);
      expect(find.text('The short version.'), findsOneWidget);
      expect(find.textContaining('could not show the full article'), findsOneWidget);
      expect(find.text('Open original'), findsOneWidget);
    });
  });
}
