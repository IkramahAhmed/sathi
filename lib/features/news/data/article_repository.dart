import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:http/http.dart' as http;

import '../../../core/net/saved_download.dart';
import '../domain/article.dart';
import 'news_store.dart';

List<ArticleBlock> _read((Uint8List, String?) page) => readArticle(page.$1, charset: page.$2);

/// Downloads a story's own web page to the phone and finds the article in it. The text
/// stays on this phone, for reading offline, and does not go through the Saathi server.
class ArticleRepository {
  const ArticleRepository(this._client, {this.store, this.timeout = const Duration(seconds: 15)});

  final http.Client _client;
  final NewsStore? store;
  final Duration timeout;

  static const _maxBytes = 4 * 1024 * 1024;

  /// The saved article, or the website's. An empty list means the site did not give a
  /// readable article. Throws [DownloadException] when the site cannot be reached.
  Future<List<ArticleBlock>> load(Uri url) async {
    final saved = store?.readArticle(url);
    if (saved != null && saved.isNotEmpty) return saved;
    final List<ArticleBlock> blocks;
    try {
      blocks = await _load(url).timeout(timeout);
    } on Exception {
      // The site gave no article before, so being offline changes nothing.
      if (saved != null) return saved;
      throw const DownloadException();
    }
    store?.writeArticle(url, blocks);
    return blocks;
  }

  Future<List<ArticleBlock>> _load(Uri url) async {
    final request = http.Request('GET', url)
      ..headers.addAll({'accept': 'text/html', 'user-agent': 'Mozilla/5.0 (compatible; Saathi reader)'});
    final response = await _client.send(request);
    final type = response.headers['content-type'] ?? '';
    if (response.statusCode >= 500 || response.statusCode == 429) throw const DownloadException();
    if (response.statusCode != 200 || !type.contains('html')) return const [];

    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      bytes.add(chunk);
      if (bytes.length > _maxBytes) return const [];
    }
    final charset = RegExp(r'charset="?([\w-]+)', caseSensitive: false).firstMatch(type)?.group(1);
    // A long page takes a moment to read, so the screen must not wait for it.
    return compute(_read, (bytes.takeBytes(), charset));
  }
}
