import 'package:http/http.dart' as http;

import '../../../core/net/saved_download.dart';
import '../../../core/sync/sync_config.dart';
import '../domain/news.dart';

/// What the screen shows.
class NewsResult {
  const NewsResult(this.list, {this.savedCopy = false});

  final NewsList list;

  /// True when the server could not be reached and this is the last list kept on the phone.
  final bool savedCopy;
}

/// Downloads the public news list.
class NewsRepository {
  NewsRepository(http.Client client, KeyValueStore store, {Duration timeout = const Duration(seconds: 15)})
    : _download = SavedDownload(
        client,
        store,
        path: '/v1/news',
        query: const {'days': '7'},
        cacheKey: 'news_last_list',
        fromJson: NewsList.fromJson,
        isEmpty: (list) => list.items.isEmpty,
        timeout: timeout,
      );

  final SavedDownload<NewsList> _download;

  /// Returns the server's list, or the saved one when it cannot be reached.
  Future<NewsResult> load(Uri server) async {
    final (:value, :savedCopy) = await _download.load(server);
    return NewsResult(value, savedCopy: savedCopy);
  }
}
