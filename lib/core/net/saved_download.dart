import 'dart:convert';

import 'package:http/http.dart' as http;

import '../sync/sync_config.dart';

/// Nothing could be downloaded and there is no saved copy.
class DownloadException implements Exception {
  const DownloadException();
}

/// Downloads public JSON and keeps the last good copy on the phone.
/// Nothing about the user is sent.
class SavedDownload<T> {
  SavedDownload(
    this._client,
    this._store, {
    required this.path,
    required this.cacheKey,
    required this.fromJson,
    required this.isEmpty,
    this.query,
    this.timeout = const Duration(seconds: 15),
  });

  final http.Client _client;
  final KeyValueStore _store;

  /// Added to the server address, for example `/v1/news`.
  final String path;
  final Map<String, String>? query;
  final String cacheKey;
  final T Function(Map<String, dynamic>) fromJson;

  /// An empty saved copy is not worth showing.
  final bool Function(T) isEmpty;
  final Duration timeout;

  /// The server's reply, or the saved one when it cannot be reached.
  Future<({T value, bool savedCopy})> load(Uri server) async {
    try {
      final base = server.path.replaceAll(RegExp(r'/+$'), '');
      final response = await _client
          .get(server.replace(path: '$base$path', queryParameters: query), headers: {'accept': 'application/json'}).timeout(timeout);
      if (response.statusCode == 200) {
        final body = utf8.decode(response.bodyBytes);
        final value = _parse(body);
        await _store.setString(cacheKey, body);
        return (value: value, savedCopy: false);
      }
    } on Exception {
      // Offline, too slow or an unreadable reply: fall back to the saved copy.
    }

    final saved = _saved();
    if (saved != null) return (value: saved, savedCopy: true);
    throw const DownloadException();
  }

  T _parse(String body) {
    try {
      return fromJson(jsonDecode(body) as Map<String, dynamic>);
    } on TypeError {
      throw const FormatException('Unexpected reply');
    }
  }

  T? _saved() {
    final body = _store.getString(cacheKey);
    if (body == null) return null;
    try {
      final value = _parse(body);
      return isEmpty(value) ? null : value;
    } on FormatException {
      return null;
    }
  }
}
