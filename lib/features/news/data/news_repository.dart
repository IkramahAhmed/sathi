import 'package:http/http.dart' as http;

import '../../../core/net/saved_download.dart';
import '../domain/news.dart';
import 'news_store.dart';

/// Downloads the public news list and keeps the last one in the store.
class NewsRepository {
  NewsRepository(http.Client client, NewsStore? store, {Duration timeout = const Duration(seconds: 15)})
    : _download = SavedDownload(
        client,
        read: () => store?.readList(),
        write: (body) async => store?.writeList(body),
        path: '/v1/news',
        query: const {'days': '7'},
        fromJson: NewsList.fromJson,
        isEmpty: (list) => list.items.isEmpty,
        timeout: timeout,
      );

  final SavedDownload<NewsList> _download;

  /// The list kept on the phone, if there is one worth showing.
  NewsList? saved() => _download.saved();

  /// The server's list. Throws [DownloadException] when it cannot be reached.
  Future<NewsList> fetch(Uri server) => _download.fetch(server);
}
