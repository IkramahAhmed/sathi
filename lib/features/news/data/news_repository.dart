import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/sync/sync_config.dart';
import '../domain/news.dart';

/// What the screen shows.
class NewsResult {
  const NewsResult(this.list, {this.savedCopy = false});

  final NewsList list;

  /// True when the server could not be reached and this is the last list kept on the phone.
  final bool savedCopy;
}

/// The list could not be downloaded and there is no saved copy.
class NewsException implements Exception {
  const NewsException();
}

/// Downloads the public news list. Nothing about the user is sent.
class NewsRepository {
  NewsRepository(this._client, this._store, {this.timeout = const Duration(seconds: 15)});

  final http.Client _client;
  final KeyValueStore _store;
  final Duration timeout;

  static const _cacheKey = 'news_last_list';

  /// Returns the server's list, or the saved one when it cannot be reached.
  Future<NewsResult> load(Uri server) async {
    try {
      final path = '${server.path.replaceAll(RegExp(r'/+$'), '')}/v1/news';
      final response = await _client
          .get(server.replace(path: path), headers: {'accept': 'application/json'}).timeout(timeout);
      if (response.statusCode == 200) {
        final body = utf8.decode(response.bodyBytes);
        final list = _parse(body);
        await _store.setString(_cacheKey, body);
        return NewsResult(list);
      }
    } on Exception {
      // Offline, too slow or an unreadable reply: fall back to the saved list.
    }

    final saved = _saved();
    if (saved != null) return NewsResult(saved, savedCopy: true);
    throw const NewsException();
  }

  NewsList _parse(String body) {
    try {
      return NewsList.fromJson(jsonDecode(body) as Map<String, dynamic>);
    } on TypeError {
      throw const FormatException('Unexpected news reply');
    }
  }

  NewsList? _saved() {
    final body = _store.getString(_cacheKey);
    if (body == null) return null;
    try {
      final list = _parse(body);
      return list.items.isEmpty ? null : list;
    } on FormatException {
      return null;
    }
  }
}
