import 'package:http/http.dart' as http;

import '../../../core/net/saved_download.dart';
import '../../../core/utils/clock.dart';
import '../domain/news.dart';
import 'article_repository.dart';
import 'news_repository.dart';
import 'news_store.dart';

/// The public news server. It needs no key, so the news works without any setup.
final newsServer = Uri.parse('https://saathi-api.ikramahahmed177.workers.dev');

/// Keeps the news readable without internet: the list, and every full article a
/// website lets Saathi read. One day of news is about 1.5 MB to download.
class OfflineNews {
  OfflineNews(this._client, this._store, this._clock, {this.alsoKeep});

  final http.Client _client;
  final NewsStore _store;
  final Clock _clock;

  /// Articles to keep even when their story has left the list.
  final Set<Uri> Function()? alsoKeep;

  /// The server makes one new list a day, so there is no hurry.
  static const _freshFor = Duration(hours: 2);
  static const _atOnce = 4;

  bool _saving = false;

  /// Downloads the news when the saved copy is old. Does nothing when offline.
  Future<void> refreshIfOld() async {
    final list = await refreshList();
    if (list != null) await saveArticles(list);
  }

  /// The saved list, downloaded again first when it is old. Null when it could not be.
  Future<NewsList?> refreshList() async {
    final savedAt = _store.savedAt;
    final repository = NewsRepository(_client, _store);
    var list = repository.saved();
    if (list == null || savedAt == null || _clock().difference(savedAt) > _freshFor) {
      try {
        list = await repository.fetch(newsServer);
      } on DownloadException {
        return null;
      }
    }
    return list;
  }

  /// Downloads the articles of [list] that are not saved yet, newest day first.
  Future<void> saveArticles(NewsList list) async {
    if (_saving || list.items.isEmpty) return;
    _saving = true;
    try {
      final urls = {for (final item in list.items) item.url, ...?alsoKeep?.call()};
      _store.keepOnly(urls);
      final articles = ArticleRepository(_client, store: _store);
      final waiting = [
        for (final url in urls)
          if (_store.readArticle(url) == null) url,
      ].iterator;
      Future<void> worker() async {
        while (waiting.moveNext()) {
          try {
            await articles.load(waiting.current);
          } on DownloadException {
            // Tried again next time.
          }
        }
      }

      await Future.wait([for (var i = 0; i < _atOnce; i++) worker()]);
    } finally {
      _saving = false;
    }
  }
}
